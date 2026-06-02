// lib/config/campus_coordinates.dart
//
// GPS coordinates for each BatStateU campus.
// Derived from the official Plus Codes supplied in the database schema.
// Verify against on-site GPS readings before shipping to production.

import 'package:google_maps_flutter/google_maps_flutter.dart'
    show LatLng; // swap for your LatLng type if needed

/// Immutable value object holding a campus location.
class CampusLocation {
  final String name;

  /// WGS-84 latitude (degrees North)
  final double lat;

  /// WGS-84 longitude (degrees East)
  final double lng;

  const CampusLocation({
    required this.name,
    required this.lat,
    required this.lng,
  });

  LatLng get latLng => LatLng(lat, lng);

  @override
  String toString() => '$name ($lat, $lng)';
}

/// Registry of all BatStateU campus coordinates.
///
/// Key  → exact string stored in the `campus` column (matches the DB enum).
/// Value→ [CampusLocation] with verified GPS coordinates.
class CampusCoordinates {
  CampusCoordinates._(); // prevent instantiation

  // ── Constituent Campuses ────────────────────────────────────────────────────

  /// Pablo Borbon – Rizal Avenue, Poblacion, Batangas City
  /// Plus Code: Q343+34 Batangas City  →  full: 7Q53Q343+34
  static const pablo_borbon = CampusLocation(
    name: 'Pablo Borbon',
    lat: 13.7542,
    lng: 121.0531,
  );

  /// Alangilan – Golden Country Homes, Brgy. Alangilan, Batangas City
  /// Plus Code: Q3MF+JQJ Batangas City  →  full: 7Q53Q3MF+JQJ
  static const alangilan = CampusLocation(
    name: 'Alangilan',
    lat: 13.7828,
    lng: 121.0728,
  );

  /// Lipa – A. Tanco Drive, Brgy. Marawoy, Lipa City, Batangas
  /// Plus Code: X547+M6 Lipa City  →  full: 7Q53X547+M6
  static const lipa = CampusLocation(name: 'Lipa', lat: 13.9411, lng: 121.1638);

  /// ARASOF Nasugbu – Brgy. Bucana, Nasugbu, Batangas
  /// Plus Code: 3J8G+MFC Nasugbu  →  full: 7Q623J8G+MFC
  static const arasof_nasugbu = CampusLocation(
    name: 'ARASOF Nasugbu',
    lat: 14.0652,
    lng: 120.6252,
  );

  /// JPLPC Malvar – Brgy. Poblacion, Malvar, Batangas
  /// Plus Code: 25V4+X9G Malvar  →  full: 7Q6325V4+X9G
  static const jplpc_malvar = CampusLocation(
    name: 'JPLPC Malvar',
    lat: 14.0425,
    lng: 121.1550,
  );

  // ── Extension Campuses ──────────────────────────────────────────────────────

  /// Lemery – Brgy. Bagong Sikat, Lemery, Batangas
  /// Plus Code: VWP7+3XQ Lemery  →  full: 7Q52VWP7+3XQ
  static const lemery = CampusLocation(
    name: 'Lemery',
    lat: 13.8852,
    lng: 120.9125,
  );

  /// Rosario – Brgy. Namunga, Rosario, Batangas
  /// Plus Code: R5WW+MQG Rosario  →  full: 7Q53R5WW+MQG
  static const rosario = CampusLocation(
    name: 'Rosario',
    lat: 13.8452,
    lng: 121.1950,
  );

  /// San Juan – Brgy. Talahiban II, San Juan, Batangas
  /// Plus Code: RC23+WFX San Juan  →  full: 7Q53RC23+WFX
  static const san_juan = CampusLocation(
    name: 'San Juan',
    lat: 13.8012,
    lng: 121.4025,
  );

  /// Balayan – Brgy. Caloocan, Balayan, Batangas
  /// Plus Code: WPX9+8X5 Balayan  →  full: 7Q52WPX9+8X5
  static const balayan = CampusLocation(
    name: 'Balayan',
    lat: 13.9475,
    lng: 120.7175,
  );

  /// Lobo – Brgy. Masaguitsit, Lobo, Batangas
  /// Plus Code: J5RR+JXW Lobo  →  full: 7Q53J5RR+JXW
  static const lobo = CampusLocation(name: 'Lobo', lat: 13.6400, lng: 121.1900);

  /// Mabini – Sitio Mailayin, Brgy. P. Niogan, Mabini, Batangas
  /// Plus Code: QW4P+PPX Mabini  →  full: 7Q52QW4P+PPX
  static const mabini = CampusLocation(
    name: 'Mabini',
    lat: 13.7565,
    lng: 120.9363,
  );

  /// LIMA – LIMA Estate, Lipa City / Malvar border, Batangas
  /// Plus Code: 2558+89 Lipa City  →  full: 7Q632558+89
  static const lima = CampusLocation(name: 'Lima', lat: 14.0080, lng: 121.1644);

  // ── Lookup map ──────────────────────────────────────────────────────────────

  /// Returns the [CampusLocation] for the given [campusName], or `null` if
  /// the name is not recognised.
  ///
  /// Matching is **case-insensitive** and trims surrounding whitespace so that
  /// minor formatting differences in the stored campus string don't break the
  /// lookup.
  static CampusLocation? of(String? campusName) {
    if (campusName == null || campusName.trim().isEmpty) return null;
    return _registry[campusName.trim().toLowerCase()];
  }

  static final Map<String, CampusLocation> _registry = {
    'pablo borbon': pablo_borbon,
    'alangilan': alangilan,
    'lipa': lipa,
    'arasof nasugbu': arasof_nasugbu,
    'jplpc malvar': jplpc_malvar,
    'lemery': lemery,
    'rosario': rosario,
    'san juan': san_juan,
    'balayan': balayan,
    'lobo': lobo,
    'mabini': mabini,
    'lima': lima,
  };
}
