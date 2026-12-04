#include "service_runtime.h"

#include <sddl.h>
#include <winsvc.h>

#include <filesystem>

#include "browser_reconnect.h"

namespace {

bool ReadAll(HANDLE pipe, void* bytes, DWORD size) {
  auto* cursor = static_cast<uint8_t*>(bytes);
  while (size) {
    DWORD read = 0;
    if (!ReadFile(pipe, cursor, size, &read, nullptr) || read == 0) return false;
    cursor += read;
    size -= read;
  }
  return true;
}

bool WriteAll(HANDLE pipe, const void* bytes, DWORD size) {
  const auto* cursor = static_cast<const uint8_t*>(bytes);
  while (size) {
    DWORD written = 0;
    if (!WriteFile(pipe, cursor, size, &written, nullptr) || written == 0)
      return false;
    cursor += written;
    size -= written;
  }
  return true;
}

std::string ProcessPath(DWORD process_id) {
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE,
                               process_id);
  if (!process) return {};
  std::wstring path(32768, L'\0');
  DWORD size = static_cast<DWORD>(path.size());
  if (!QueryFullProcessImageNameW(process, 0, path.data(), &size)) size = 0;
  CloseHandle(process);
  path.resize(size);
  const int bytes = WideCharToMultiByte(CP_UTF8, 0, path.data(), size, nullptr,
                                        0, nullptr, nullptr);
  std::string output(bytes, '\0');
  if (bytes)
    WideCharToMultiByte(CP_UTF8, 0, path.data(), size, output.data(), bytes,
                        nullptr, nullptr);
  return output;
}

std::filesystem::path ModuleDirectory() {
  std::wstring path(32768, L'\0');
  const DWORD size = GetModuleFileNameW(
      nullptr, path.data(), static_cast<DWORD>(path.size()));
  path.resize(size);
  std::error_code error;
  return std::filesystem::weakly_canonical(
      std::filesystem::path(path).parent_path(), error);
}

std::wstring Wide(const std::string& value) {
  const int input_size = static_cast<int>(value.size());
  const int size = MultiByteToWideChar(CP_UTF8, 0, value.data(), input_size,
                                       nullptr, 0);
  std::wstring output(size, L'\0');
  if (size)
    MultiByteToWideChar(CP_UTF8, 0, value.data(), input_size, output.data(),
                        size);
  return output;
}

}  // namespace

ServiceRuntime::ServiceRuntime() = default;
ServiceRuntime::~ServiceRuntime() { Stop(); }

bool ServiceRuntime::Initialize(std::string*) {
  routes_.Cleanup();
  diagnostics_.Log("Windows routing service started");
  return true;
}

void ServiceRuntime::Run(HANDLE stop_event) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  ConvertStringSecurityDescriptorToSecurityDescriptorW(
      L"D:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;GRGW;;;IU)", SDDL_REVISION_1,
      &descriptor, nullptr);
  SECURITY_ATTRIBUTES attributes{sizeof(attributes), descriptor, FALSE};
  while (!stopping_) {
    HANDLE pipe = CreateNamedPipeW(
        netpilot::kPipeName, PIPE_ACCESS_DUPLEX,
        PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
        16, netpilot::kMaxFrameBytes, netpilot::kMaxFrameBytes, 0,
        descriptor ? &attributes : nullptr);
    if (pipe == INVALID_HANDLE_VALUE) break;
    const bool connected = ConnectNamedPipe(pipe, nullptr) ||
                           GetLastError() == ERROR_PIPE_CONNECTED;
    if (connected && !stopping_) ServeClient(pipe);
    FlushFileBuffers(pipe);
    DisconnectNamedPipe(pipe);
    CloseHandle(pipe);
    if (WaitForSingleObject(stop_event, 0) == WAIT_OBJECT_0) break;
  }
  if (descriptor) LocalFree(descriptor);
}

void ServiceRuntime::Stop() {
  if (stopping_.exchange(true)) return;
  routes_.Cleanup();
  HANDLE wake = CreateFileW(netpilot::kPipeName, GENERIC_READ | GENERIC_WRITE,
                            0, nullptr, OPEN_EXISTING, 0, nullptr);
  if (wake != INVALID_HANDLE_VALUE) CloseHandle(wake);
  diagnostics_.Log("Windows routing service stopped; managed routes removed");
}

bool ServiceRuntime::AuthorizeClient(HANDLE pipe, std::string* error) const {
  ULONG process_id = 0;
  if (!GetNamedPipeClientProcessId(pipe, &process_id)) {
    *error = "could not identify named-pipe client";
    return false;
  }
  const auto path = ProcessPath(process_id);
  std::filesystem::path executable = Wide(path);
  if (_wcsicmp(executable.filename().c_str(), L"netpilot_desktop.exe") != 0 &&
      _wcsicmp(executable.filename().c_str(), L"NetPilotMaintenance.exe") != 0) {
    *error = "named-pipe client is not NetPilot Desktop";
    return false;
  }
  std::error_code canonical_error;
  const auto parent = std::filesystem::weakly_canonical(
      executable.parent_path(), canonical_error);
  if (canonical_error ||
      _wcsicmp(parent.c_str(), ModuleDirectory().c_str()) != 0) {
    *error = "named-pipe client is outside the NetPilot installation directory";
    return false;
  }
  return true;
}

bool ServiceRuntime::ServeClient(HANDLE pipe) {
  std::string authorization_error;
  if (!AuthorizeClient(pipe, &authorization_error)) {
    diagnostics_.Log("Rejected service client: " + authorization_error);
    return false;
  }
  netpilot::FrameHeader header;
  if (!ReadAll(pipe, &header, sizeof(header)) ||
      header.magic != netpilot::kProtocolMagic ||
      header.version != netpilot::kProtocolVersion ||
      header.payload_size > netpilot::kMaxFrameBytes) {
    diagnostics_.Log("Rejected malformed service frame");
    return false;
  }
  std::vector<uint8_t> payload(header.payload_size);
  if (header.payload_size &&
      !ReadAll(pipe, payload.data(), header.payload_size)) {
    return false;
  }
  ULONG client_pid = 0;
  DWORD client_session = 0xffffffffu;
  if (GetNamedPipeClientProcessId(pipe, &client_pid))
    ProcessIdToSessionId(client_pid, &client_session);
  const auto response = Dispatch(
      static_cast<netpilot::Operation>(header.operation), payload,
      client_session);
  header.payload_size = static_cast<uint32_t>(response.size());
  return WriteAll(pipe, &header, sizeof(header)) &&
         (response.empty() ||
          WriteAll(pipe, response.data(), header.payload_size));
}

std::vector<uint8_t> ServiceRuntime::Dispatch(
    netpilot::Operation operation, const std::vector<uint8_t>& payload,
    uint32_t client_session) {
  netpilot::BufferWriter writer;
  if (operation == netpilot::Operation::kPing ||
      operation == netpilot::Operation::kStatus) {
    netpilot::EncodeStatus(Status(), &writer);
  } else if (operation == netpilot::Operation::kReconcileRoutes) {
    netpilot::BufferReader reader(payload);
    std::vector<netpilot::RouteSpec> desired;
    netpilot::ReconcileResult result;
    if (!netpilot::DecodeRoutes(&reader, &desired)) {
      result.errors.push_back("invalid route request");
    } else {
      std::scoped_lock lock(mutex_);
      result = routes_.Reconcile(desired);
      if (!result.connection_reset_destinations.empty()) {
        std::string warning;
        result.restarted_processes = BrowserReconnect::Reconnect(
            result.connection_reset_destinations, client_session, &warning);
        if (!warning.empty()) diagnostics_.Log("[NetPilot] " + warning);
        for (const auto& process : result.restarted_processes)
          diagnostics_.Log("[NetPilot] Reconnected browser networking: " +
                           process.name + " (PID " +
                           std::to_string(process.pid) + ")");
      }
      for (const auto& check : result.route_checks)
        diagnostics_.Log("[NetPilot] Route check " + check.destination +
                         " expected=" + check.expected_interface +
                         " actual=" + check.actual_interface +
                         (check.verified ? " verified" : " FAILED " + check.message));
      diagnostics_.Log("Route reconcile desired=" +
                       std::to_string(desired.size()) + " added=" +
                       std::to_string(result.added) + " removed=" +
                       std::to_string(result.removed));
    }
    netpilot::EncodeReconcileResult(result, &writer);
  } else if (operation == netpilot::Operation::kDiagnostics) {
    const auto lines = diagnostics_.Snapshot();
    writer.WriteU32(static_cast<uint32_t>(lines.size()));
    for (const auto& line : lines) writer.WriteString(line);
  } else if (operation == netpilot::Operation::kCleanup) {
    std::scoped_lock lock(mutex_);
    routes_.Cleanup();
    netpilot::EncodeStatus(Status("system state cleaned"), &writer);
  } else {
    netpilot::EncodeStatus(Status("unsupported service operation"), &writer);
  }
  return writer.bytes();
}

netpilot::ServiceStatus ServiceRuntime::Status(
    const std::string& message) const {
  netpilot::ServiceStatus status;
  status.service_ready = true;
  status.message = message.empty() ? "Windows routing service is ready" : message;
  return status;
}
