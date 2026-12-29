/// Typed models for Option C Room Scanning (Android ARCore, iOS RoomPlan LiDAR,
/// and Guided 4-Wall Camera fallback).

class ScanCapabilities {
  const ScanCapabilities({
    required this.platform,
    required this.hasLiDAR,
    required this.arCoreSupported,
    required this.depthApiSupported,
    required this.statusMessage,
  });

  final String platform;
  final bool hasLiDAR;
  final bool arCoreSupported;
  final bool depthApiSupported;
  final String statusMessage;

  String get recommendedSensorType {
    if (hasLiDAR) return 'roomplan_lidar';
    if (depthApiSupported) return 'arcore_depth';
    return 'guided_4wall';
  }

  String get badgeLabel {
    if (hasLiDAR) return 'iPhone LiDAR Ready';
    if (depthApiSupported) return 'ARCore Depth Ready';
    if (arCoreSupported) return 'ARCore Ready (Guided Capture)';
    return 'Standard Camera · Guided 4-Wall';
  }

  static const ScanCapabilities fallback = ScanCapabilities(
    platform: 'unknown',
    hasLiDAR: false,
    arCoreSupported: false,
    depthApiSupported: false,
    statusMessage: 'Using Guided 4-Wall Capture (works on every phone).',
  );
}

class ScannedOpening {
  const ScannedOpening({
    required this.openingType, // door | window | arch
    required this.widthFt,
    required this.heightFt,
    this.offsetFt = 1.0,
  });

  final String openingType;
  final double widthFt;
  final double heightFt;
  final double offsetFt;

  double get areaSqft => widthFt * heightFt;

  Map<String, dynamic> toJson() => {
        'opening_type': openingType,
        'width_ft': widthFt,
        'height_ft': heightFt,
        'offset_ft': offsetFt,
      };
}

class ScannedWall {
  const ScannedWall({
    required this.label,
    required this.lengthFt,
    this.confirmed = false,
    this.imageStorageKey,
    this.openings = const [],
  });

  final String label; // North | East | South | West
  final double lengthFt;
  final bool confirmed;
  final String? imageStorageKey;
  final List<ScannedOpening> openings;

  double get openingsAreaSqft =>
      openings.fold(0.0, (sum, o) => sum + o.areaSqft);

  ScannedWall copyWith({
    double? lengthFt,
    bool? confirmed,
    String? imageStorageKey,
    List<ScannedOpening>? openings,
  }) {
    return ScannedWall(
      label: label,
      lengthFt: lengthFt ?? this.lengthFt,
      confirmed: confirmed ?? this.confirmed,
      imageStorageKey: imageStorageKey ?? this.imageStorageKey,
      openings: openings ?? this.openings,
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'length_ft': lengthFt,
        'confirmed': confirmed,
        if (imageStorageKey != null) 'image_storage_key': imageStorageKey,
        'openings': openings.map((o) => o.toJson()).toList(),
      };
}

class PlacedFurnitureItem {
  const PlacedFurnitureItem({
    required this.id,
    this.productId,
    required this.name,
    required this.widthFt,
    required this.depthFt,
    required this.heightFt,
    required this.xFt,
    required this.zFt,
    this.colorHex,
    this.rotated = false,
  });

  final String id;
  final String? productId;
  final String name;
  final double widthFt;
  final double depthFt;
  final double heightFt;
  final double xFt; // left edge from West wall
  final double zFt; // top edge from North wall
  final String? colorHex;
  final bool rotated;

  double get effWidth => rotated ? depthFt : widthFt;
  double get effDepth => rotated ? widthFt : depthFt;

  bool isOutOfBounds(double roomLen, double roomWid, double roomHeight) =>
      xFt < -0.01 ||
      zFt < -0.01 ||
      xFt + effWidth > roomLen + 0.01 ||
      zFt + effDepth > roomWid + 0.01 ||
      heightFt > roomHeight;

  bool overlaps(PlacedFurnitureItem other) {
    return xFt < other.xFt + other.effWidth &&
        xFt + effWidth > other.xFt &&
        zFt < other.zFt + other.effDepth &&
        zFt + effDepth > other.zFt;
  }

  PlacedFurnitureItem copyWith({
    double? xFt,
    double? zFt,
    bool? rotated,
    String? colorHex,
  }) =>
      PlacedFurnitureItem(
        id: id,
        productId: productId,
        name: name,
        widthFt: widthFt,
        depthFt: depthFt,
        heightFt: heightFt,
        xFt: xFt ?? this.xFt,
        zFt: zFt ?? this.zFt,
        colorHex: colorHex ?? this.colorHex,
        rotated: rotated ?? this.rotated,
      );

  Map<String, dynamic> toJson() => {
        if (productId != null) 'product_id': productId,
        'name': name,
        'width_ft': widthFt,
        'depth_ft': depthFt,
        'height_ft': heightFt,
        'x_ft': xFt,
        'z_ft': zFt,
        if (colorHex != null && colorHex!.isNotEmpty) 'color_hex': colorHex,
        'rotated': rotated,
      };
}

class RoomScanResult {
  const RoomScanResult({
    required this.roomType,
    required this.sensorType,
    required this.lengthFt,
    required this.widthFt,
    required this.heightFt,
    required this.walls,
    this.placedFurniture = const [],
    this.wallHexColor,
  });

  final String roomType;
  final String sensorType;
  final double lengthFt;
  final double widthFt;
  final double heightFt;
  final List<ScannedWall> walls;
  final List<PlacedFurnitureItem> placedFurniture;
  final String? wallHexColor;

  Map<String, dynamic> toJson() => {
        'room_type': roomType,
        'sensor_type': sensorType,
        'length_ft': lengthFt,
        'width_ft': widthFt,
        'height_ft': heightFt,
        'walls': walls.map((w) => w.toJson()).toList(),
        'placed_furniture': placedFurniture.map((f) => f.toJson()).toList(),
        if (wallHexColor != null && wallHexColor!.isNotEmpty)
          'wall_hex_color': wallHexColor,
      };
}
