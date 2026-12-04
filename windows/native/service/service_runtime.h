#ifndef NETPILOT_NATIVE_SERVICE_SERVICE_RUNTIME_H_
#define NETPILOT_NATIVE_SERVICE_SERVICE_RUNTIME_H_

#include <atomic>
#include <mutex>
#include <string>
#include <vector>

#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include "../common/netpilot_protocol.h"
#include "diagnostics.h"
#include "route_manager.h"

class ServiceRuntime {
 public:
  ServiceRuntime();
  ~ServiceRuntime();

  bool Initialize(std::string* error);
  void Run(HANDLE stop_event);
  void Stop();

 private:
  bool ServeClient(HANDLE pipe);
  bool AuthorizeClient(HANDLE pipe, std::string* error) const;
  std::vector<uint8_t> Dispatch(netpilot::Operation operation,
                                const std::vector<uint8_t>& payload,
                                uint32_t client_session);
  netpilot::ServiceStatus Status(const std::string& message = {}) const;

  mutable std::mutex mutex_;
  Diagnostics diagnostics_;
  RouteManager routes_;
  std::atomic<bool> stopping_{false};
};

#endif
