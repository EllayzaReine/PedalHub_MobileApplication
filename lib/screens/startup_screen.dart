import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'login_screen.dart';

class StartupScreen extends StatelessWidget {
  const StartupScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Spacer(),

              // Logo/App Icon with custom image
              Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withOpacity(0.1),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Center(
                  child: ClipOval(
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 300,
                      height: 300,
                      fit: BoxFit.cover,
                      // Fallback to original icon if image fails
                      errorBuilder: (context, error, stackTrace) {
                        return Icon(
                          Icons.directions_bike,
                          size: 60,
                          color: AppTheme.redColor,
                        );
                      },
                    ),
                  ),
                ),
              ),
              SizedBox(height: 32),

              // App Name
              Text(
                'Pedalhub',
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                  letterSpacing: 1.2,
                ),
              ),
              SizedBox(height: 12),

              // Tagline
              Text(
                'Your Campus Bike Sharing Solution',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),

              Spacer(),

              // Login Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => LoginScreen()),
                    );
                  },
                  child: Text('Login', style: TextStyle(fontSize: 16)),
                ),
              ),
              SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
