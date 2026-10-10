final class StorePaymentProfile {
  const StorePaymentProfile({
    required this.version,
    this.upiVpa,
    this.upiPayeeName,
  });

  final int version;
  final String? upiVpa;
  final String? upiPayeeName;

  bool get isConfigured =>
      upiVpa != null &&
      upiVpa!.trim().isNotEmpty &&
      upiPayeeName != null &&
      upiPayeeName!.trim().isNotEmpty;

  factory StorePaymentProfile.fromJson(Map<String, dynamic> json) {
    return StorePaymentProfile(
      version: json['version'] as int? ?? 0,
      upiVpa: json['upi_vpa'] as String?,
      upiPayeeName: json['upi_payee_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'upi_vpa': upiVpa,
        'upi_payee_name': upiPayeeName,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StorePaymentProfile &&
          runtimeType == other.runtimeType &&
          version == other.version &&
          upiVpa == other.upiVpa &&
          upiPayeeName == other.upiPayeeName;

  @override
  int get hashCode => Object.hash(version, upiVpa, upiPayeeName);
}
