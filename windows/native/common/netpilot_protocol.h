#ifndef NETPILOT_NATIVE_COMMON_NETPILOT_PROTOCOL_H_
#define NETPILOT_NATIVE_COMMON_NETPILOT_PROTOCOL_H_

#include <cstdint>
#include <string>
#include <vector>

namespace netpilot {

constexpr uint32_t kProtocolMagic = 0x4E504C54;  // NPLT
constexpr uint16_t kProtocolVersion = 3;
constexpr wchar_t kPipeName[] = L"\\\\.\\pipe\\NetPilotService.v3";
constexpr uint32_t kMaxFrameBytes = 4 * 1024 * 1024;

enum class Operation : uint16_t {
  kPing = 1,
  kStatus = 2,
  kReconcileRoutes = 3,
  kDiagnostics = 6,
  kCleanup = 7,
};

#pragma pack(push, 1)
struct FrameHeader {
  uint32_t magic = kProtocolMagic;
  uint16_t version = kProtocolVersion;
  uint16_t operation = 0;
  uint32_t payload_size = 0;
};
#pragma pack(pop)

struct RouteSpec {
  std::string destination;
  std::string gateway;
  std::string interface_luid;
  std::string tag;
};

struct ServiceStatus {
  bool service_ready = false;
  std::string message;
};

struct ReconcileResult {
  struct RouteCheck {
    std::string destination;
    std::string expected_interface;
    std::string expected_gateway;
    std::string actual_interface;
    std::string actual_gateway;
    bool exact_present = false;
    bool verified = false;
    std::string message;
  };
  struct RestartedProcess {
    uint32_t pid = 0;
    std::string name;
  };
  bool ok = false;
  uint32_t added = 0;
  uint32_t removed = 0;
  std::vector<std::string> errors;
  std::vector<RouteCheck> route_checks;
  std::vector<std::string> connection_reset_destinations;
  std::vector<RestartedProcess> restarted_processes;
};

class BufferWriter {
 public:
  void WriteU8(uint8_t value);
  void WriteU32(uint32_t value);
  void WriteString(const std::string& value);
  const std::vector<uint8_t>& bytes() const { return bytes_; }

 private:
  std::vector<uint8_t> bytes_;
};

class BufferReader {
 public:
  explicit BufferReader(const std::vector<uint8_t>& bytes) : bytes_(bytes) {}
  bool ReadU8(uint8_t* value);
  bool ReadU32(uint32_t* value);
  bool ReadString(std::string* value);
  bool done() const { return offset_ == bytes_.size(); }

 private:
  const std::vector<uint8_t>& bytes_;
  size_t offset_ = 0;
};

void EncodeRoutes(const std::vector<RouteSpec>& routes, BufferWriter* writer);
bool DecodeRoutes(BufferReader* reader, std::vector<RouteSpec>* routes);
void EncodeStatus(const ServiceStatus& status, BufferWriter* writer);
bool DecodeStatus(BufferReader* reader, ServiceStatus* status);
void EncodeReconcileResult(const ReconcileResult& result,
                           BufferWriter* writer);
bool DecodeReconcileResult(BufferReader* reader, ReconcileResult* result);

bool IsValidRoute(const RouteSpec& route, std::string* error);

}  // namespace netpilot

#endif
