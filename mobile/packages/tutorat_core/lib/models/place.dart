class Place {
  final String id;
  final String name;
  final double lat;
  final double lon;
  final String type;   // ex: cafe, library, university, school
  final String? address;

  Place({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
    required this.type,
    this.address,
  });

  @override
  String toString() => '$name ($type) @ $lat,$lon';
}
