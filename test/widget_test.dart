import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:netpilot_desktop/app/netpilot_app.dart';
import 'package:netpilot_desktop/core/models/routing_rule.dart';
import 'package:netpilot_desktop/core/platform/network_platform.dart';
import 'package:netpilot_desktop/features/routing_rules/data/rules_repository.dart';
import 'package:netpilot_desktop/features/routing_rules/domain/netpilot_controller.dart';

void main() {
  testWidgets('Windows UI uses routing-engine language and native chrome', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = NetPilotController(
      platform: FakeNetworkPlatform(),
      rulesRepository: MemoryRulesRepository(),
    );
    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();

    expect(find.byTooltip('Close'), findsNothing);
    expect(find.text('Apps'), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Windows Routing Engine'), findsOneWidget);
    expect(find.text('Launch at login'), findsNothing);
  });

  testWidgets('macOS launch at login switch changes the native setting', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final platform = FakeNetworkPlatform();
    final controller = NetPilotController(
      platform: platform,
      rulesRepository: MemoryRulesRepository(),
    );
    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Launch at login'), findsOneWidget);
    expect(platform.launchAtLoginEnabled, isFalse);

    await tester.tap(find.byKey(const ValueKey('launch-at-login-switch')));
    await tester.pumpAndSettle();
    expect(platform.launchAtLoginEnabled, isTrue);
    expect(controller.launchAtLoginStatus.enabled, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Settings switches between custom routing and system defaults', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = NetPilotController(
      platform: FakeNetworkPlatform(),
      rulesRepository: MemoryRulesRepository(),
    );
    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Custom routing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('custom-routing-switch')));
    await tester.pumpAndSettle();
    expect(find.textContaining('System Default is active'), findsOneWidget);
  });

  testWidgets('Settings warns when system routes could not be removed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final platform = _FailingRoutePlatform();
    final controller = NetPilotController(
      platform: platform,
      rulesRepository: MemoryRulesRepository(),
    );
    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    platform.fail = true;
    await tester.tap(find.byKey(const ValueKey('custom-routing-switch')));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be removed'), findsOneWidget);
  });

  testWidgets('home shows interfaces and add rule', (tester) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = NetPilotController(
      platform: FakeNetworkPlatform(),
      rulesRepository: MemoryRulesRepository(),
    );

    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('NetPilot'))).brightness,
      Brightness.dark,
    );
    expect(find.text('NetPilot'), findsOneWidget);
    expect(find.text('Add rule'), findsOneWidget);
    expect(find.text('Import'), findsNothing);
    expect(find.text('Export'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Site transfer'));
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Import'))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Export'))
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('Networks'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wi-Fi'), findsWidgets);

    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    expect(find.text('Add routing rule'), findsOneWidget);
  });

  testWidgets('rule expands discovered sub-rules and toggles one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = MemoryRulesRepository();
    await repo.save([
      RoutingRule(
        id: 'parent',
        rawDestination: 'https://example.test',
        kind: DestinationKind.url,
        normalizedDestination: 'example.test',
        interfaceId: 'en7',
        enabled: true,
        resolvedIps: const ['203.0.113.1'],
        status: RuleStatus.pending,
        updatedAt: DateTime(2026),
        dependencyScanStatus: DependencyScanStatus.succeeded,
        subRules: const [
          RoutingSubRule(
            id: 'child',
            destination: 'api.example.test',
            kind: DestinationKind.hostname,
            enabled: true,
            resolvedIps: ['203.0.113.2'],
            status: RuleStatus.pending,
          ),
        ],
      ),
    ]);
    final controller = NetPilotController(
      platform: FakeNetworkPlatform(),
      rulesRepository: repo,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(NetPilotApp(controller: controller));
    await controller.start();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('subrules-parent')));
    await tester.pumpAndSettle();
    expect(find.text('Discovered dependencies'), findsOneWidget);
    expect(find.text('api.example.test'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('subrule-toggle-child')));
    await tester.pumpAndSettle();
    expect(controller.rules.single.subRules.single.enabled, isFalse);
  });

  testWidgets('creates, expands, and edits a mixed destination group', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = NetPilotController(
      platform: FakeNetworkPlatform(
        resolveMap: {
          'relay.example.test': ['203.0.113.91'],
        },
      ),
      rulesRepository: MemoryRulesRepository(),
    );
    addTearDown(controller.dispose);
    await controller.start();
    await tester.pumpWidget(NetPilotApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Apps'), findsNothing);
    await tester.tap(find.text('Add group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('group-name')), 'Dota 2');
    await tester.enterText(
      find.byKey(const ValueKey('group-destinations')),
      '198.51.100.1\nrelay.example.test',
    );
    await tester.tap(find.text('Save & apply'));
    await tester.pumpAndSettle();

    final group = controller.rules.single;
    expect(find.text('Dota 2'), findsOneWidget);
    expect(find.text('relay.example.test'), findsNothing);
    await tester.tap(find.byKey(ValueKey('subrules-${group.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Domains'), findsOneWidget);
    expect(find.text('IPv4 addresses'), findsOneWidget);
    expect(find.text('relay.example.test'), findsOneWidget);
    expect(find.text('198.51.100.1'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit group'));
    await tester.pumpAndSettle();
    expect(find.text('198.51.100.1\nrelay.example.test'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('group-destinations')),
      '198.51.100.2\nrelay.example.test',
    );
    await tester.tap(find.text('Save & apply'));
    await tester.pumpAndSettle();
    expect(find.text('198.51.100.1'), findsNothing);
    expect(find.text('198.51.100.2'), findsOneWidget);
  });
}

class _FailingRoutePlatform extends FakeNetworkPlatform {
  bool fail = false;

  @override
  Future<ApplyRoutesResult> reconcileRoutes(List<DesiredRoute> desired) {
    if (fail) throw StateError('Helper unavailable');
    return super.reconcileRoutes(desired);
  }
}
