import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class WeatherWidget extends StatefulWidget {
  const WeatherWidget({Key? key}) : super(key: key);

  @override
  State<WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends State<WeatherWidget> {
  // TODO: Replace with your OpenWeatherMap API key
  static const String _apiKey = 'eb5d9a575300b209567743ccb198ca03';

  bool _isLoading = true;
  String _condition = 'sunny';
  int _temperature = 28;
  int _humidity = 65;
  String _locationName = 'Unknown';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchWeather();
  }

  Future<void> _fetchWeather() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Check location permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permissions are denied');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions are permanently denied');
      }

      // Flush stale cached position then get fresh fix
      await Geolocator.getLastKnownPosition(); // drain cache
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      // Fetch weather data
      final url = Uri.parse(
        'https://api.openweathermap.org/data/2.5/weather?lat=${position.latitude}&lon=${position.longitude}&units=metric&appid=$_apiKey',
      );

      final response = await http
          .get(url)
          .timeout(
            Duration(seconds: 10),
            onTimeout: () => throw Exception('Request timeout'),
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        final place = placemarks.first;
        print('🌍 LAT: ${position.latitude}, LON: ${position.longitude}');
        print('🌤️ WEATHER LOCATION: ${data['name']}');
        print('🌡️ TEMP: ${data['main']['temp']}');

        setState(() {
          _temperature = data['main']['temp'].round();
          _humidity = data['main']['humidity'];
          _condition = data['weather'][0]['main'];
          _locationName = place.subLocality ?? place.locality ?? data['name'];
          _isLoading = false;
        });
      } else {
        throw Exception('Failed to load weather: ${response.statusCode}');
      }
    } catch (e) {
      print('Error fetching weather: $e');
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
        // Use default values
        _condition = _getDefaultWeatherCondition();
      });
    }
  }

  String _getDefaultWeatherCondition() {
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 18) {
      return 'Clear';
    } else {
      return 'Clear';
    }
  }

  IconData _getWeatherIcon(String condition) {
    switch (condition.toLowerCase()) {
      case 'clear':
      case 'sunny':
        return Icons.wb_sunny;
      case 'rain':
      case 'drizzle':
        return Icons.water_drop;
      case 'clouds':
      case 'cloudy':
        return Icons.cloud;
      case 'thunderstorm':
        return Icons.thunderstorm;
      case 'snow':
        return Icons.ac_unit;
      case 'mist':
      case 'fog':
      case 'haze':
        return Icons.blur_on;
      default:
        return Icons.wb_cloudy;
    }
  }

  Color _getWeatherColor(String condition) {
    switch (condition.toLowerCase()) {
      case 'clear':
      case 'sunny':
        return Colors.orange;
      case 'rain':
      case 'drizzle':
      case 'thunderstorm':
        return Colors.blue;
      case 'clouds':
      case 'cloudy':
      case 'mist':
      case 'fog':
      case 'haze':
        return Colors.grey;
      case 'snow':
        return Colors.lightBlue;
      default:
        return Colors.blueGrey;
    }
  }

  String _getBikingCondition(String weather) {
    switch (weather.toLowerCase()) {
      case 'clear':
      case 'sunny':
        return 'Great for biking!';
      case 'clouds':
      case 'cloudy':
        return 'Good for biking';
      case 'rain':
      case 'drizzle':
      case 'thunderstorm':
        return 'Not ideal for biking';
      case 'mist':
      case 'fog':
      case 'haze':
        return 'Be careful';
      default:
        return 'Check conditions';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        padding: EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.orange, Colors.orange.withOpacity(0.7)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _getWeatherColor(_condition),
            _getWeatherColor(_condition).withOpacity(0.7),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _getWeatherColor(_condition).withOpacity(0.3),
            blurRadius: 15,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Today\'s Weather',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withOpacity(0.9),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(width: 8),
                      InkWell(
                        onTap: _fetchWeather,
                        child: Icon(
                          Icons.refresh,
                          size: 16,
                          color: Colors.white.withOpacity(0.9),
                        ),
                      ),
                    ],
                  ),
                  if (_locationName != 'Unknown') ...[
                    SizedBox(height: 2),
                    Text(
                      _locationName,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.7),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                  SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_temperature°',
                        style: TextStyle(
                          fontSize: 48,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          height: 1,
                        ),
                      ),
                      SizedBox(width: 8),
                      Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'C',
                          style: TextStyle(
                            fontSize: 20,
                            color: Colors.white.withOpacity(0.9),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4),
                  Text(
                    _condition.toUpperCase(),
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.9),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1,
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    SizedBox(height: 4),
                    Text(
                      'Using default data',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withOpacity(0.7),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
              Icon(
                _getWeatherIcon(_condition),
                size: 80,
                color: Colors.white.withOpacity(0.9),
              ),
            ],
          ),
          SizedBox(height: 16),
          Divider(color: Colors.white.withOpacity(0.3)),
          SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildWeatherDetail(
                icon: Icons.water_drop_outlined,
                label: 'Humidity',
                value: '$_humidity%',
              ),
              _buildWeatherDetail(
                icon: Icons.pedal_bike,
                label: 'Condition',
                value: _getBikingCondition(_condition),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherDetail({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: Colors.white.withOpacity(0.9), size: 20),
        SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withOpacity(0.8),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
