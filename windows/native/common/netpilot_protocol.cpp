#include "netpilot_protocol.h"

#include <cstring>
#include <regex>

namespace netpilot {

void BufferWriter::WriteU8(uint8_t value) { bytes_.push_back(value); }

void BufferWriter::WriteU32(uint32_t value) {
  const auto* begin = reinterpret_cast<const uint8_t*>(&value);
  bytes_.insert(bytes_.end(), begin, begin + sizeof(value));
}

void BufferWriter::WriteString(const std::string& value) {
  WriteU32(static_cast<uint32_t>(value.size()));
  bytes_.insert(bytes_.end(), value.begin(), value.end());
}

bool BufferReader::ReadU8(uint8_t* value) {
  if (offset_ + 1 > bytes_.size()) return false;
  *value = bytes_[offset_++];
  return true;
}

bool BufferReader::ReadU32(uint32_t* value) {
  if (offset_ + sizeof(*value) > bytes_.size()) return false;
  std::memcpy(value, bytes_.data() + offset_, sizeof(*value));
  offset_ += sizeof(*value);
  return true;
}

bool BufferReader::ReadString(std::string* value) {
  uint32_t size = 0;
  if (!ReadU32(&size) || size > kMaxFrameBytes ||
      offset_ + size > bytes_.size()) {
    return false;
  }
  value->assign(reinterpret_cast<const char*>(bytes_.data() + offset_), size);
  offset_ += size;
  return true;
}

void EncodeRoutes(const std::vector<RouteSpec>& routes, BufferWriter* writer) {
  writer->WriteU32(static_cast<uint32_t>(routes.size()));
  for (const auto& route : routes) {
    writer->WriteString(route.destination);
    writer->WriteString(route.gateway);
    writer->WriteString(route.interface_luid);
    writer->WriteString(route.tag);
  }
}

bool DecodeRoutes(BufferReader* reader, std::vector<RouteSpec>* routes) {
  uint32_t count = 0;
  if (!reader->ReadU32(&count) || count > 4096) return false;
  routes->clear();
  routes->reserve(count);
  for (uint32_t i = 0; i < count; ++i) {
    RouteSpec route;
    if (!reader->ReadString(&route.destination) ||
        !reader->ReadString(&route.gateway) ||
        !reader->ReadString(&route.interface_luid) ||
        !reader->ReadString(&route.tag)) {
      return false;
    }
    routes->push_back(std::move(route));
  }
  return reader->done();
}

void EncodeStatus(const ServiceStatus& status, BufferWriter* writer) {
  writer->WriteU8(status.service_ready);
  writer->WriteString(status.message);
}

bool DecodeStatus(BufferReader* reader, ServiceStatus* status) {
  uint8_t service = 0;
  if (!reader->ReadU8(&service) || !reader->ReadString(&status->message)) {
    return false;
  }
  status->service_ready = service != 0;
  return reader->done();
}

void EncodeReconcileResult(const ReconcileResult& result,
                           BufferWriter* writer) {
  writer->WriteU8(result.ok);
  writer->WriteU32(result.added);
  writer->WriteU32(result.removed);
  writer->WriteU32(static_cast<uint32_t>(result.errors.size()));
  for (const auto& error : result.errors) writer->WriteString(error);
  writer->WriteU32(static_cast<uint32_t>(result.route_checks.size()));
  for (const auto& check : result.route_checks) {
    writer->WriteString(check.destination);
    writer->WriteString(check.expected_interface);
    writer->WriteString(check.expected_gateway);
    writer->WriteString(check.actual_interface);
    writer->WriteString(check.actual_gateway);
    writer->WriteU8(check.exact_present ? 1 : 0);
    writer->WriteU8(check.verified ? 1 : 0);
    writer->WriteString(check.message);
  }
  writer->WriteU32(static_cast<uint32_t>(result.connection_reset_destinations.size()));
  for (const auto& destination : result.connection_reset_destinations)
    writer->WriteString(destination);
  writer->WriteU32(static_cast<uint32_t>(result.restarted_processes.size()));
  for (const auto& process : result.restarted_processes) {
    writer->WriteU32(process.pid);
    writer->WriteString(process.name);
  }
}

bool DecodeReconcileResult(BufferReader* reader, ReconcileResult* result) {
  uint8_t ok = 0;
  uint32_t count = 0;
  if (!reader->ReadU8(&ok) || !reader->ReadU32(&result->added) ||
      !reader->ReadU32(&result->removed) || !reader->ReadU32(&count) ||
      count > 4096) {
    return false;
  }
  result->ok = ok != 0;
  for (uint32_t i = 0; i < count; ++i) {
    std::string error;
    if (!reader->ReadString(&error)) return false;
    result->errors.push_back(std::move(error));
  }
  if (!reader->ReadU32(&count) || count > 4096) return false;
  for (uint32_t i = 0; i < count; ++i) {
    ReconcileResult::RouteCheck check;
    uint8_t exact_present = 0;
    uint8_t verified = 0;
    if (!reader->ReadString(&check.destination) ||
        !reader->ReadString(&check.expected_interface) ||
        !reader->ReadString(&check.expected_gateway) ||
        !reader->ReadString(&check.actual_interface) ||
        !reader->ReadString(&check.actual_gateway) ||
        !reader->ReadU8(&exact_present) ||
        !reader->ReadU8(&verified) || !reader->ReadString(&check.message))
      return false;
    check.exact_present = exact_present != 0;
    check.verified = verified != 0;
    result->route_checks.push_back(std::move(check));
  }
  if (!reader->ReadU32(&count) || count > 4096) return false;
  for (uint32_t i = 0; i < count; ++i) {
    std::string destination;
    if (!reader->ReadString(&destination)) return false;
    result->connection_reset_destinations.push_back(std::move(destination));
  }
  if (!reader->ReadU32(&count) || count > 4096) return false;
  for (uint32_t i = 0; i < count; ++i) {
    ReconcileResult::RestartedProcess process;
    if (!reader->ReadU32(&process.pid) || !reader->ReadString(&process.name))
      return false;
    result->restarted_processes.push_back(std::move(process));
  }
  return reader->done();
}

bool IsValidRoute(const RouteSpec& route, std::string* error) {
  static const std::regex cidr(
      R"(^((25[0-5]|2[0-4][0-9]|[01]?[0-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9]?[0-9])\/(3[0-2]|[12]?[0-9])$)");
  static const std::regex ipv4(
      R"(^((25[0-5]|2[0-4][0-9]|[01]?[0-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9]?[0-9])$)");
  static const std::regex luid(R"(^[0-9]{1,20}$)");
  if (!std::regex_match(route.destination, cidr)) *error = "invalid CIDR";
  else if (!route.gateway.empty() && !std::regex_match(route.gateway, ipv4))
    *error = "invalid gateway";
  else if (!std::regex_match(route.interface_luid, luid))
    *error = "invalid adapter LUID";
  else if (route.tag.rfind("netpilot:", 0) != 0 || route.tag.size() > 200)
    *error = "invalid route tag";
  else
    return true;
  return false;
}

}  // namespace netpilot
