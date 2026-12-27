import 'model_serialization.dart';

/// Represents a user's skin profile and known ingredient allergies.
class UserProfile {
  /// Creates a [UserProfile] and validates that [sensitivityLevel] is 1-5.
  UserProfile({
    this.id,
    required this.skinType,
    required this.sensitivityLevel,
    required List<String> allergies,
  }) : allergies = List<String>.unmodifiable(allergies) {
    RangeError.checkValueInInterval(
      sensitivityLevel,
      minSensitivityLevel,
      maxSensitivityLevel,
      'sensitivityLevel',
    );
  }

  static const int minSensitivityLevel = 1;
  static const int maxSensitivityLevel = 5;

  final int? id;
  final String skinType;
  final int sensitivityLevel;
  final List<String> allergies;

  /// Deserializes a [UserProfile] from a SQLite row map.
  factory UserProfile.fromMap(Map<String, Object?> map) {
    return UserProfile(
      id: readOptionalInt(map, 'id'),
      skinType: readRequiredString(map, 'skin_type'),
      sensitivityLevel: readRequiredInt(map, 'sensitivity_level'),
      allergies: decodeStringList(map['allergies'], fieldName: 'allergies'),
    );
  }

  /// Serializes this profile into a SQLite row map.
  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'skin_type': skinType,
      'sensitivity_level': sensitivityLevel,
      'allergies': encodeStringList(allergies),
    };
  }

  /// Returns a copy of this profile with the given fields updated.
  UserProfile copyWith({
    int? id,
    String? skinType,
    int? sensitivityLevel,
    List<String>? allergies,
  }) {
    return UserProfile(
      id: id ?? this.id,
      skinType: skinType ?? this.skinType,
      sensitivityLevel: sensitivityLevel ?? this.sensitivityLevel,
      allergies: allergies ?? this.allergies,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is UserProfile &&
        other.id == id &&
        other.skinType == skinType &&
        other.sensitivityLevel == sensitivityLevel &&
        stringListsEqual(other.allergies, allergies);
  }

  @override
  int get hashCode =>
      Object.hash(id, skinType, sensitivityLevel, Object.hashAll(allergies));

  @override
  String toString() {
    return 'UserProfile(id: $id, skinType: $skinType, '
        'sensitivityLevel: $sensitivityLevel, allergies: $allergies)';
  }
}
