import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:netpilot_desktop/core/models/routing_rule.dart';
import 'package:netpilot_desktop/core/platform/network_platform.dart';
import 'package:netpilot_desktop/core/utils/destination_parser.dart';
import 'package:netpilot_desktop/features/routing_rules/data/rules_repository.dart';
import 'package:netpilot_desktop/features/routing_rules/data/rules_transfer.dart';
import 'package:netpilot_desktop/features/routing_rules/domain/netpilot_controller.dart';

void main() {
  late _GroupNetworkPlatform platform;
  late MemoryRulesRepository repository;
  late NetPilotController controller;

  setUp(() async {
    platform = _GroupNetworkPlatform();
    repository = MemoryRulesRepository();
    controller = NetPilotController(
      platform: platform,
      rulesRepository: repository,
    );
    addTearDown(controller.dispose);
    await controller.start();
  });

  test(
    'a mixed group applies only its enabled members and keeps their IDs',
    () async {
      await controller.upsertGroup(
        name: 'Dota 2',
        destinations: '198.51.100.1, RELAY.example.test\n198.51.100.1',
        interfaceId: 'en7',
      );

      final group = controller.rules.single;
      expect(group.kind, DestinationKind.group);
      expect(group.rawDestination, isEmpty);
      expect(group.status, RuleStatus.applied);
      expect(platform.lookups, [('relay.example.test', 'en7')]);
      expect(platform.managed.map((route) => route.destinationCidr), [
        '198.51.100.1/32',
        '203.0.113.91/32',
      ]);

      final relay = group.subRules.last;
      await controller.setSubRuleEnabled(group.id, relay.id, false);
      await controller.upsertGroup(
        id: group.id,
        name: 'Game traffic',
        destinations: 'relay.example.test\n198.51.100.2',
        interfaceId: 'en0',
      );

      final saved = (await repository.load()).single;
      expect(saved.label, 'Game traffic');
      expect(saved.subRules.first.id, relay.id);
      expect(saved.subRules.first.enabled, isFalse);
      expect(platform.managed.single.interfaceName, 'en0');
      expect(platform.managed.single.destinationCidr, '198.51.100.2/32');
      await controller.setRuleEnabled(saved.id, false);
      expect(platform.managed, isEmpty);
      await controller.setRuleEnabled(saved.id, true);
      expect(platform.managed.single.destinationCidr, '198.51.100.2/32');
    },
  );

  test(
    'a group accepts 182 exact destinations and validates before saving',
    () async {
      final batch = [
        for (var index = 1; index <= 182; index++) '198.51.100.$index',
      ];
      await controller.upsertGroup(
        name: 'Match relays',
        destinations: '\tIP Addresses:\t${batch.join('\n\t')}',
        interfaceId: 'en7',
      );
      final group = controller.rules.single;
      expect(
        platform.managed.map((route) => route.destinationCidr),
        unorderedEquals(batch.map((address) => '$address/32')),
      );
      await expectLater(
        controller.upsertGroup(
          id: group.id,
          name: 'Invalid edit',
          destinations: '198.51.100.1\n2001:db8::1',
          interfaceId: 'en7',
        ),
        throwsA(isA<DestinationParseException>()),
      );
      expect((await repository.load()).single.label, 'Match relays');
      expect(platform.managed, hasLength(182));
      await expectLater(
        controller.upsertGroup(
          name: 'Invalid address',
          destinations: '300.0.0.1',
          interfaceId: 'en7',
        ),
        throwsA(isA<DestinationParseException>()),
      );
    },
  );

  test(
    'backup preserves groups and imports them paused on the chosen network',
    () async {
      await controller.upsertGroup(
        name: 'Relay group',
        destinations: 'relay.example.test\n198.51.100.1',
        interfaceId: 'en7',
      );
      final group = controller.rules.single;
      await controller.setSubRuleEnabled(
        group.id,
        group.subRules.last.id,
        false,
      );
      const transfer = RulesTransfer();
      final exported = transfer.encode(controller.rules);
      expect(jsonDecode(exported)['version'], 2);
      final imported = transfer.decode(exported).single;
      expect(imported.kind, DestinationKind.group);
      expect(imported.label, 'Relay group');
      expect(imported.subRules.last.enabled, isFalse);
      await controller.deleteRule(group.id);

      expect(
        await controller.importRules(
          [imported],
          interfaceMapping: {'en7': 'en0'},
        ),
        1,
      );
      expect(platform.managed, isEmpty);
      final restored = controller.rules.single;
      expect(restored.interfaceId, 'en0');
      expect(restored.enabled, isFalse);
      await controller.setRuleEnabled(restored.id, true);
      expect(platform.managed.single.destinationCidr, '203.0.113.91/32');
      expect(platform.managed.single.interfaceName, 'en0');
    },
  );

  test('a pending group edit cannot restore a deleted group', () async {
    await controller.upsertGroup(
      name: 'Match relays',
      destinations: '198.51.100.1',
      interfaceId: 'en7',
    );
    final id = controller.rules.single.id;
    final saving = controller.upsertGroup(
      id: id,
      name: 'Edit in flight',
      destinations: 'slow.example.test',
      interfaceId: 'en7',
    );
    await controller.deleteRule(id);
    platform.delayed.complete(const ResolveHostResult(ips: ['203.0.113.77']));
    await saving;
    expect(await repository.load(), isEmpty);
    expect(platform.managed, isEmpty);
  });

  test(
    'an unresolved domain leaves the other routes active and can refresh',
    () async {
      await controller.upsertGroup(
        name: 'Mixed DNS',
        destinations: 'missing.example.test\n198.51.100.1',
        interfaceId: 'en7',
      );
      expect(controller.rules.single.status, RuleStatus.unresolved);
      expect(platform.managed.single.destinationCidr, '198.51.100.1/32');

      platform.resolveMap = {
        'missing.example.test': ['203.0.113.92'],
      };
      await controller.refreshResolutions();
      expect(controller.rules.single.status, RuleStatus.applied);
      expect(platform.managed, hasLength(2));
    },
  );

  test(
    'legacy IP rules with members can become groups without losing toggles',
    () async {
      const relay = RoutingSubRule(
        id: 'legacy-relay',
        destination: 'relay.example.test',
        kind: DestinationKind.hostname,
        enabled: false,
        resolvedIps: ['203.0.113.91'],
        status: RuleStatus.pending,
      );
      await repository.save([
        RoutingRule(
          id: 'legacy-rule',
          label: 'Dota 2 — LAN',
          rawDestination: '198.51.100.1',
          kind: DestinationKind.ipv4,
          normalizedDestination: '198.51.100.1',
          interfaceId: 'en7',
          enabled: true,
          resolvedIps: const ['198.51.100.1'],
          status: RuleStatus.pending,
          updatedAt: DateTime(2026),
          subRules: const [relay],
        ),
      ]);
      await controller.start();
      await controller.upsertGroup(
        id: 'legacy-rule',
        name: 'Dota 2 — LAN',
        destinations: '198.51.100.1\nrelay.example.test',
        interfaceId: 'en7',
      );
      final group = controller.rules.single;
      expect(group.id, 'legacy-rule');
      expect(group.kind, DestinationKind.group);
      expect(group.subRules.last.id, 'legacy-relay');
      expect(group.subRules.last.enabled, isFalse);
      expect(platform.managed.single.destinationCidr, '198.51.100.1/32');
    },
  );

  test('overlapping file saves persist the latest complete group', () async {
    final folder = await Directory.systemTemp.createTemp(
      'netpilot-group-test-',
    );
    addTearDown(() => folder.delete(recursive: true));
    final fileRepository = FileRulesRepository(
      directoryProvider: () async => folder,
    );
    await controller.upsertGroup(
      name: 'Disk round-trip',
      destinations: '198.51.100.1 relay.example.test',
      interfaceId: 'en7',
    );
    final group = controller.rules.single;
    await Future.wait([
      fileRepository.save([group]),
      fileRepository.save([
        group.copyWith(label: 'Final group', enabled: false),
      ]),
    ]);
    final reloaded = (await fileRepository.load()).single;
    expect(reloaded.label, 'Final group');
    expect(reloaded.kind, DestinationKind.group);
    expect(reloaded.enabled, isFalse);
    expect(reloaded.subRules.map((child) => child.destination), [
      '198.51.100.1',
      'relay.example.test',
    ]);
  });
}

class _GroupNetworkPlatform extends FakeNetworkPlatform {
  _GroupNetworkPlatform()
    : super(
        resolveMap: {
          'relay.example.test': ['203.0.113.91'],
        },
      );

  final lookups = <(String, String?)>[];
  final delayed = Completer<ResolveHostResult>();

  @override
  Future<ResolveHostResult> resolveHost(String host, {String? interfaceId}) {
    lookups.add((host, interfaceId));
    return host == 'slow.example.test'
        ? delayed.future
        : super.resolveHost(host, interfaceId: interfaceId);
  }
}
