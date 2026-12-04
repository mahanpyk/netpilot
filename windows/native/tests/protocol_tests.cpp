#include <cstdlib>
#include <iostream>

#include "../common/netpilot_protocol.h"

namespace {

void Check(bool condition, const char* message) {
  if (condition) return;
  std::cerr << "NetPilot protocol test failed: " << message << '\n';
  std::exit(EXIT_FAILURE);
}

}  // namespace

int main() {
  const std::vector<netpilot::RouteSpec> routes = {
      {"203.0.113.10/32", "192.168.8.1", "123456", "netpilot:rule"}};
  netpilot::BufferWriter route_writer;
  netpilot::EncodeRoutes(routes, &route_writer);
  netpilot::BufferReader route_reader(route_writer.bytes());
  std::vector<netpilot::RouteSpec> decoded_routes;
  Check(netpilot::DecodeRoutes(&route_reader, &decoded_routes),
        "route payload should decode");
  Check(decoded_routes.size() == 1, "one route should decode");
  Check(decoded_routes[0].interface_luid == "123456",
        "route LUID should round trip");
  std::string error;
  Check(netpilot::IsValidRoute(decoded_routes[0], &error),
        "valid route should pass validation");
  auto injection = decoded_routes[0];
  injection.interface_luid = "1 & powershell";
  Check(!netpilot::IsValidRoute(injection, &error),
        "injected LUID should fail validation");

  netpilot::ServiceStatus service_status;
  service_status.service_ready = true;
  service_status.message = "Windows routing service is ready";
  netpilot::BufferWriter status_writer;
  netpilot::EncodeStatus(service_status, &status_writer);
  netpilot::BufferReader status_reader(status_writer.bytes());
  netpilot::ServiceStatus decoded_status;
  Check(netpilot::DecodeStatus(&status_reader, &decoded_status) &&
            decoded_status.service_ready &&
            decoded_status.message == service_status.message,
        "route-only service status should round trip");

  netpilot::ReconcileResult reconcile;
  reconcile.ok = true;
  reconcile.added = 1;
  reconcile.route_checks.push_back({"203.0.113.10/32", "123456",
                                    "192.168.8.1", "123456",
                                    "192.168.8.1", true, true, ""});
  reconcile.connection_reset_destinations.push_back("203.0.113.10/32");
  reconcile.restarted_processes.push_back({424, "chrome.exe Network Service"});
  netpilot::BufferWriter reconcile_writer;
  netpilot::EncodeReconcileResult(reconcile, &reconcile_writer);
  netpilot::BufferReader reconcile_reader(reconcile_writer.bytes());
  netpilot::ReconcileResult decoded_reconcile;
  Check(netpilot::DecodeReconcileResult(&reconcile_reader, &decoded_reconcile),
        "reconcile response should decode");
  Check(decoded_reconcile.ok && decoded_reconcile.added == 1 &&
            decoded_reconcile.route_checks.size() == 1 &&
            decoded_reconcile.route_checks[0].exact_present &&
            decoded_reconcile.route_checks[0].verified &&
            decoded_reconcile.connection_reset_destinations.size() == 1 &&
            decoded_reconcile.restarted_processes.size() == 1 &&
            decoded_reconcile.restarted_processes[0].pid == 424,
        "route verification and browser refresh should round trip");

  std::cout << "NetPilot protocol tests passed\n";
  return 0;
}
