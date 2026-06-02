import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';

class ApplicationHistoryScreen extends StatefulWidget {
  final int applicationId;

  const ApplicationHistoryScreen({Key? key, required this.applicationId})
    : super(key: key);

  @override
  State<ApplicationHistoryScreen> createState() =>
      _ApplicationHistoryScreenState();
}

class _ApplicationHistoryScreenState extends State<ApplicationHistoryScreen> {
  Map<String, dynamic>? _application;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadApplication();
  }

  Future<void> _loadApplication() async {
    setState(() => _isLoading = true);

    try {
      final response = await SupabaseConfig.client
          .from('borrowing_applications')
          .select('*')
          .eq('id', widget.applicationId)
          .single();

      setState(() {
        _application = response;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading application: $e');
      setState(() => _isLoading = false);
    }
  }

  String _getRejectedBy(String status) {
    switch (status) {
      case 'rejected_sdo':
        return 'Student Development Office (SDO)';
      case 'rejected_vice':
        return 'Vice Chancellor\'s Office';
      case 'rejected_health':
        return 'Health Services Office';
      case 'rejected_chancellor':
        return 'Chancellor\'s Office';
      default:
        return 'Unknown';
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return 'N/A';
    try {
      final date = DateTime.parse(dateStr);
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[date.month - 1]} ${date.day}, ${date.year}';
    } catch (e) {
      return 'N/A';
    }
  }

  Future<void> _viewPDF() async {
    if (_application == null || _application!['application_pdf_url'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF not available'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Container(
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppTheme.redColor),
              SizedBox(height: 16),
              Text('Loading PDF...'),
            ],
          ),
        ),
      ),
    );

    try {
      final pdfUrl = _application!['application_pdf_url'] as String;
      final response = await http.get(Uri.parse(pdfUrl));
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/application_${widget.applicationId}.pdf');
      await file.writeAsBytes(response.bodyBytes);

      Navigator.pop(context);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              _PDFViewerScreen(pdfPath: file.path, title: 'Application Form'),
        ),
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load PDF'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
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
            'Application Details',
            style: TextStyle(
              color: AppTheme.darkColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    if (_application == null) {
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
            'Application Details',
            style: TextStyle(
              color: AppTheme.darkColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: Center(child: Text('Application not found')),
      );
    }

    final status = _application!['status'] as String;
    final rejectionReason = _application!['rejection_reason'] as String?;
    final controlNumber = _application!['control_number'] ?? 'N/A';
    final createdAt = _application!['created_at'] as String?;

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
          'Application Details',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.red, width: 2),
              ),
              child: Column(
                children: [
                  Icon(Icons.cancel, size: 64, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Application Rejected',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Control No: $controlNumber',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Disapproved By
            _buildInfoCard(
              icon: Icons.business,
              title: 'Disapproved By',
              value: _getRejectedBy(status),
              color: Colors.red,
            ),
            SizedBox(height: 16),

            // Date
            _buildInfoCard(
              icon: Icons.calendar_today,
              title: 'Application Date',
              value: _formatDate(createdAt),
              color: AppTheme.greenLightColor,
            ),
            SizedBox(height: 16),

            // Reason
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.red.withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.red),
                      SizedBox(width: 8),
                      Text(
                        'Rejection Reason',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rejectionReason ?? 'No reason provided',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.darkColor,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // View PDF Button
            if (_application!['application_pdf_url'] != null)
              ElevatedButton.icon(
                onPressed: _viewPDF,
                icon: Icon(Icons.picture_as_pdf),
                label: Text('View Application Form (PDF)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                  minimumSize: Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3), width: 2),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Simple PDF Viewer
class _PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;

  const _PDFViewerScreen({required this.pdfPath, required this.title});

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
          title,
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Container(
        margin: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: PDFView(filePath: pdfPath),
        ),
      ),
    );
  }
}
