import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';
import '../../config/app_theme.dart';

class LocationSelectionScreen extends StatefulWidget {
  const LocationSelectionScreen({Key? key}) : super(key: key);

  @override
  State<LocationSelectionScreen> createState() =>
      _LocationSelectionScreenState();
}

class _LocationSelectionScreenState extends State<LocationSelectionScreen> {
  // Predefined campus locations
  final List<Map<String, dynamic>> _campusLocations = [
    {
      'name':
          'BatStateU Science, Technology, Engineering and Environment Research - STEER Hub',
      'address': 'Q3MF+VF Batangas City, Batangas',
      'lat': 13.7849,
      'lng': 121.0734,
    },
    {
      'name': 'BatStateU Alangilan Campus CEAFA Building',
      'address': 'Q3MF+MW2, Batangas City, Batangas',
      'lat': 13.7844,
      'lng': 121.0744,
    },
    {
      'name': 'BatStateU Alangilan Campus CIT Building',
      'address': 'Alangilan, Batangas City',
      'lat': 13.785116,
      'lng': 121.073706,
    },
    {
      'name': 'BatStateU Alangilan Campus Registration Office',
      'address': 'Q3PF+2J5',
      'lat': 13.7825,
      'lng': 121.0741,
    },
    {
      'name': 'BatStateU Alangilan Campus Fitness Development Center',
      'address': 'Alangilan, Batangas City',
      'lat': 13.784277,
      'lng': 121.074215,
    },
    {
      'name': 'BatStateU Alangilan Campus CICS Building',
      'address': 'Alangilan, Batangas City',
      'lat': 13.783836,
      'lng': 121.074112,
    },
    {
      'name': 'BatStateU Alangilan Campus RGR Building',
      'address': 'Alangilan, Batangas City',
      'lat': 13.783633,
      'lng': 121.074279,
    },
    {
      'name': 'BatStateU Alangilan Campus Food Innovation Center',
      'address': 'Q3MF+FXX, Unnamed Road, Batangas City, Batangas',
      'lat': 13.7836,
      'lng': 121.0748,
    },
    {
      'name': 'BatStateU Alangilan Campus KIST Park',
      'address': 'Q3MF+2HG, Batangas City, Batangas',
      'lat': 13.7825,
      'lng': 121.0738,
    },
    {
      'name': 'BatStateU Alangilan Campus RGO Building',
      'address': 'Alangilan, Batangas City',
      'lat': 13.783391,
      'lng': 121.074733,
    },
  ];

  String? _selectedLocation;
  bool _isOutsideCampus = false;
  TextEditingController _customAddressController = TextEditingController();
  TextEditingController _mapSearchController = TextEditingController();

  // Map state
  GoogleMapController? _mapController;
  LatLng _selectedMapLocation = LatLng(13.7565, 121.0583); // Default: BatStateU
  bool _showMap = false;

  // Search state
  bool _isSearching = false;

  @override
  void dispose() {
    _customAddressController.dispose();
    _mapSearchController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
  }

  void _onMapTap(LatLng position) {
    setState(() {
      _selectedMapLocation = position;
    });
  }

  void _confirmLocation() {
    if (_isOutsideCampus) {
      // Outside campus
      if (_customAddressController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please enter your destination address'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        return;
      }

      if (!_showMap) {
        // Show map to select exact location
        setState(() {
          _showMap = true;
        });
        return;
      }

      // Return outside campus data
      Navigator.pop(context, {
        'name': _customAddressController.text.trim(),
        'address': _customAddressController.text.trim(),
        'lat': _selectedMapLocation.latitude,
        'lng': _selectedMapLocation.longitude,
        'isOutsideCampus': true,
      });
    } else {
      // Campus location
      if (_selectedLocation == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please select a destination'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        return;
      }

      final location = _campusLocations.firstWhere(
        (loc) => loc['name'] == _selectedLocation,
      );

      Navigator.pop(context, {
        'name': location['name'],
        'address': location['address'],
        'lat': location['lat'],
        'lng': location['lng'],
        'isOutsideCampus': false,
      });
    }
  }

  Future<void> _searchPlace(String query) async {
    if (query.trim().isEmpty) {
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      // Use geocoding package instead of HTTP API
      List<Location> locations = await locationFromAddress(query);

      if (locations.isNotEmpty && mounted) {
        final location = LatLng(locations[0].latitude, locations[0].longitude);

        setState(() {
          _selectedMapLocation = location;
          _isSearching = false;
        });

        // Move camera to selected location
        _mapController?.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: location, zoom: 18),
          ),
        );

        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Location found!'),
            backgroundColor: AppTheme.greenLightColor,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Location not found. Try a different search term.'),
            backgroundColor: AppTheme.redColor,
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _showMap ? 'Select on Map' : 'Select Destination',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
      ),
      body: _showMap ? _buildMapView() : _buildLocationList(),
      bottomNavigationBar: Container(
        padding: EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withOpacity(0.1),
              blurRadius: 10,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: ElevatedButton(
            onPressed: _confirmLocation,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              padding: EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              _showMap ? 'Confirm Location' : 'Continue',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocationList() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Where are you going?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          SizedBox(height: 16),

          // Campus Locations
          Text(
            'Campus Locations',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.darkColor.withOpacity(0.7),
            ),
          ),
          SizedBox(height: 12),
          ..._campusLocations.map(
            (location) => _buildLocationCard(
              location['name'],
              location['address'],
              false,
            ),
          ),
          SizedBox(height: 16),

          // Outside Campus Option
          Text(
            'Other',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.darkColor.withOpacity(0.7),
            ),
          ),
          SizedBox(height: 12),
          _buildOutsideCampusCard(),
        ],
      ),
    );
  }

  Widget _buildLocationCard(String name, String address, bool isOutside) {
    final isSelected = _selectedLocation == name && !_isOutsideCampus;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedLocation = name;
          _isOutsideCampus = false;
          _showMap = false;
        });
      },
      child: Container(
        margin: EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? AppTheme.redColor
                : AppTheme.darkColor.withOpacity(0.1),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.redColor.withOpacity(0.1)
                    : AppTheme.darkColor.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.location_on,
                color: isSelected ? AppTheme.redColor : AppTheme.darkColor,
                size: 24,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    address,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, color: AppTheme.redColor),
          ],
        ),
      ),
    );
  }

  Widget _buildOutsideCampusCard() {
    return InkWell(
      onTap: () {
        setState(() {
          _isOutsideCampus = true;
          _selectedLocation = null;
        });
      },
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isOutsideCampus
                ? AppTheme.redColor
                : AppTheme.darkColor.withOpacity(0.1),
            width: _isOutsideCampus ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isOutsideCampus
                        ? AppTheme.redColor.withOpacity(0.1)
                        : AppTheme.darkColor.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.explore,
                    color: _isOutsideCampus
                        ? AppTheme.redColor
                        : AppTheme.darkColor,
                    size: 24,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Outside Campus',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ),
                if (_isOutsideCampus)
                  Icon(Icons.check_circle, color: AppTheme.redColor),
              ],
            ),
            if (_isOutsideCampus) ...[
              SizedBox(height: 16),
              TextField(
                controller: _customAddressController,
                decoration: InputDecoration(
                  hintText: 'Enter exact location/address',
                  prefixIcon: Icon(
                    Icons.edit_location,
                    color: AppTheme.redColor,
                  ),
                  filled: true,
                  fillColor: AppTheme.whiteColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: AppTheme.darkColor.withOpacity(0.1),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppTheme.redColor, width: 2),
                  ),
                ),
              ),
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.greenLightColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: AppTheme.greenLightColor,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Next step: Select exact location on satellite map',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.darkColor.withOpacity(0.7),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMapView() {
    return Stack(
      children: [
        GoogleMap(
          onMapCreated: _onMapCreated,
          initialCameraPosition: CameraPosition(
            target: _selectedMapLocation,
            zoom: 17,
          ),
          mapType: MapType.hybrid,
          onTap: _onMapTap,
          markers: {
            Marker(
              markerId: MarkerId('selected'),
              position: _selectedMapLocation,
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
            ),
          },
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
        ),

        // Search Bar
        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.whiteColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.darkColor.withOpacity(0.1),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: TextField(
              controller: _mapSearchController,
              decoration: InputDecoration(
                hintText: 'Search location (e.g., SM Batangas)',
                prefixIcon: Icon(Icons.search, color: AppTheme.redColor),
                suffixIcon: _isSearching
                    ? Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.redColor,
                          ),
                        ),
                      )
                    : (_mapSearchController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.clear,
                                color: AppTheme.darkColor.withOpacity(0.5),
                              ),
                              onPressed: () {
                                setState(() {
                                  _mapSearchController.clear();
                                });
                              },
                            )
                          : null),
                filled: true,
                fillColor: AppTheme.whiteColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  _searchPlace(value);
                }
              },
            ),
          ),
        ),

        // Info card at bottom
        Positioned(
          bottom: 16,
          left: 16,
          right: 16,
          child: Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.whiteColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.darkColor.withOpacity(0.1),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.touch_app, color: AppTheme.redColor, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tap map to adjust pin or search above',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  'Lat: ${_selectedMapLocation.latitude.toStringAsFixed(6)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                ),
                Text(
                  'Lng: ${_selectedMapLocation.longitude.toStringAsFixed(6)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
