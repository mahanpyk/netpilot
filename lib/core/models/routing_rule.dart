import 'package:flutter/foundation.dart';

enum DestinationKind { hostname, url, ipv4, cidr, group }

enum RuleStatus { pending, applied, unresolved, error }

enum DependencyScanStatus { notApplicable, pending, succeeded, failed }

@immutable
class RoutingSubRule {
  const RoutingSubRule({
    required this.id,
    required this.destination,
    required this.kind,
    required this.enabled,
    required this.resolvedIps,
    required this.status,
    this.lastError,
  });

  final String id;
  final String destination;
  final DestinationKind kind;
  final bool enabled;
  final List<String> resolvedIps;
  final RuleStatus status;
  final String? lastError;

  RoutingSubRule copyWith({
    String? id,
    String? destination,
    DestinationKind? kind,
    bool? enabled,
    List<String>? resolvedIps,
    RuleStatus? status,
    String? lastError,
    bool clearLastError = false,
  }) {
    return RoutingSubRule(
      id: id ?? this.id,
      destination: destination ?? this.destination,
      kind: kind ?? this.kind,
      enabled: enabled ?? this.enabled,
      resolvedIps: resolvedIps ?? this.resolvedIps,
      status: status ?? this.status,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'destination': destination,
    'kind': kind.name,
    'enabled': enabled,
    'resolvedIps': resolvedIps,
    'status': status.name,
    'lastError': lastError,
  };

  factory RoutingSubRule.fromJson(Map<String, Object?> json) {
    return RoutingSubRule(
      id: json['id'] as String,
      destination: json['destination'] as String,
      kind: DestinationKind.values.byName(
        (json['kind'] as String?) ?? DestinationKind.hostname.name,
      ),
      enabled: json['enabled'] as bool? ?? true,
      resolvedIps: (json['resolvedIps'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      status: RuleStatus.values.byName(
        (json['status'] as String?) ?? RuleStatus.pending.name,
      ),
      lastError: json['lastError'] as String?,
    );
  }
}

@immutable
class RoutingRule {
  static const maxSubRules = 256;

  const RoutingRule({
    required this.id,
    required this.rawDestination,
    required this.kind,
    required this.normalizedDestination,
    required this.interfaceId,
    required this.enabled,
    required this.resolvedIps,
    required this.status,
    required this.updatedAt,
    this.subRules = const [],
    this.dependencyScanStatus = DependencyScanStatus.notApplicable,
    this.dependencyScanError,
    this.label,
    this.lastError,
    this.hostIpv4,
  });

  final String id;
  final String? label;
  final String rawDestination;
  final DestinationKind kind;
  final String normalizedDestination;
  final String interfaceId;
  final bool enabled;
  final List<String> resolvedIps;
  final RuleStatus status;
  final String? lastError;
  final DateTime updatedAt;

  /// Explicit LAN address for this hostname, also reconciled into managed hosts.
  final String? hostIpv4;
  final List<RoutingSubRule> subRules;
  final DependencyScanStatus dependencyScanStatus;
  final String? dependencyScanError;

  bool get isGroup => kind == DestinationKind.group;

  bool get canEditAsGroup =>
      isGroup ||
      (hostIpv4 == null &&
          (kind == DestinationKind.hostname || kind == DestinationKind.ipv4) &&
          subRules.isNotEmpty);

  RoutingRule copyWith({
    String? id,
    String? label,
    String? rawDestination,
    DestinationKind? kind,
    String? normalizedDestination,
    String? interfaceId,
    bool? enabled,
    List<String>? resolvedIps,
    RuleStatus? status,
    String? lastError,
    DateTime? updatedAt,
    List<RoutingSubRule>? subRules,
    DependencyScanStatus? dependencyScanStatus,
    String? dependencyScanError,
    bool clearLastError = false,
    bool clearDependencyScanError = false,
    String? hostIpv4,
    bool clearHostIpv4 = false,
  }) {
    return RoutingRule(
      id: id ?? this.id,
      label: label ?? this.label,
      rawDestination: rawDestination ?? this.rawDestination,
      kind: kind ?? this.kind,
      normalizedDestination:
          normalizedDestination ?? this.normalizedDestination,
      interfaceId: interfaceId ?? this.interfaceId,
      enabled: enabled ?? this.enabled,
      resolvedIps: resolvedIps ?? this.resolvedIps,
      status: status ?? this.status,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      updatedAt: updatedAt ?? this.updatedAt,
      subRules: subRules ?? this.subRules,
      dependencyScanStatus: dependencyScanStatus ?? this.dependencyScanStatus,
      dependencyScanError: clearDependencyScanError
          ? null
          : (dependencyScanError ?? this.dependencyScanError),
      hostIpv4: clearHostIpv4 ? null : (hostIpv4 ?? this.hostIpv4),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'rawDestination': rawDestination,
    'kind': kind.name,
    'normalizedDestination': normalizedDestination,
    'interfaceId': interfaceId,
    'enabled': enabled,
    'resolvedIps': resolvedIps,
    'status': status.name,
    'lastError': lastError,
    'updatedAt': updatedAt.toIso8601String(),
    'subRules': subRules.map((subRule) => subRule.toJson()).toList(),
    'dependencyScanStatus': dependencyScanStatus.name,
    'dependencyScanError': dependencyScanError,
    'hostIpv4': hostIpv4,
  };

  factory RoutingRule.fromJson(Map<String, Object?> json) {
    return RoutingRule(
      id: json['id'] as String,
      label: json['label'] as String?,
      rawDestination: json['rawDestination'] as String,
      kind: DestinationKind.values.byName(json['kind'] as String),
      normalizedDestination: json['normalizedDestination'] as String,
      interfaceId: json['interfaceId'] as String,
      enabled: json['enabled'] as bool? ?? true,
      resolvedIps: (json['resolvedIps'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      status: RuleStatus.values.byName(
        (json['status'] as String?) ?? RuleStatus.pending.name,
      ),
      lastError: json['lastError'] as String?,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      subRules: (json['subRules'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map(
            (entry) =>
                RoutingSubRule.fromJson(Map<String, Object?>.from(entry)),
          )
          .toList(),
      dependencyScanStatus: DependencyScanStatus.values.byName(
        (json['dependencyScanStatus'] as String?) ??
            DependencyScanStatus.notApplicable.name,
      ),
      dependencyScanError: json['dependencyScanError'] as String?,
      hostIpv4: json['hostIpv4'] as String?,
    );
  }
}

@immutable
class DesiredRoute {
  const DesiredRoute({
    required this.destinationCidr,
    required this.interfaceName,
    required this.ruleId,
    this.gateway,
  });

  final String destinationCidr;
  final String? gateway;
  final String interfaceName;
  final String ruleId;

  String get tag => 'netpilot:$ruleId';

  Map<String, Object?> toMap() => {
    'destination': destinationCidr,
    'gateway': gateway,
    'interfaceId': interfaceName,
    'interfaceName': interfaceName,
    'tag': tag,
  };

  @override
  bool operator ==(Object other) {
    return other is DesiredRoute &&
        other.destinationCidr == destinationCidr &&
        other.gateway == gateway &&
        other.interfaceName == interfaceName &&
        other.ruleId == ruleId;
  }

  @override
  int get hashCode =>
      Object.hash(destinationCidr, gateway, interfaceName, ruleId);
}
