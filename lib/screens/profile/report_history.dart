import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';

class ReportHistoryScreen extends StatefulWidget {
  const ReportHistoryScreen({Key? key}) : super(key: key);

  @override
  State<ReportHistoryScreen> createState() => _ReportHistoryScreenState();
}

class _ReportHistoryScreenState extends State<ReportHistoryScreen> {
  List<Map<String, dynamic>> _reports = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;

      if (userId == null) {
        throw Exception('User not logged in');
      }

      final response = await SupabaseConfig.client
          .from('bike_reports')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      setState(() {
        _reports = List<Map<String, dynamic>>.from(response);
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading reports: $e');
      setState(() {
        _errorMessage = 'Failed to load reports';
        _isLoading = false;
      });
    }
  }

  String _getIssueTypeLabel(String type) {
    switch (type) {
      case 'mechanical_issue':
        return 'Mechanical Issue';
      case 'electrical_issue':
        return 'Electrical Issue';
      case 'damage':
        return 'Damage';
      case 'docking_station_issue':
        return 'Docking Station';
      case 'cleanliness':
        return 'Cleanliness';
      case 'safety_concern':
        return 'Safety Concern';
      case 'other':
        return 'Other';
      default:
        return type;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'submitted':
        return Colors.blue;
      case 'under_review':
        return Colors.orange;
      case 'in_progress':
        return Colors.purple;
      case 'resolved':
        return AppTheme.greenLightColor;
      case 'rejected':
        return AppTheme.redColor;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'submitted':
        return Icons.upload_file;
      case 'under_review':
        return Icons.search;
      case 'in_progress':
        return Icons.build;
      case 'resolved':
        return Icons.check_circle;
      case 'rejected':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  String _getPriorityLabel(String priority) {
    switch (priority.toLowerCase()) {
      case 'urgent':
        return 'URGENT';
      case 'high':
        return 'HIGH';
      case 'medium':
        return 'MEDIUM';
      case 'low':
        return 'LOW';
      default:
        return priority.toUpperCase();
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'urgent':
        return Colors.red.shade700;
      case 'high':
        return Colors.orange.shade700;
      case 'medium':
        return Colors.blue.shade700;
      case 'low':
        return Colors.grey.shade700;
      default:
        return Colors.grey;
    }
  }

  String _formatDateTime(String? dateTimeStr) {
    if (dateTimeStr == null) return 'N/A';

    try {
      final dateTime = DateTime.parse(dateTimeStr);
      final now = DateTime.now();
      final difference = now.difference(dateTime);

      if (difference.inDays > 0) {
        return '${difference.inDays}d ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return 'N/A';
    }
  }

  Future<String?> _getImageUrl(String? photoUrl) async {
    if (photoUrl == null || photoUrl.isEmpty) {
      return null;
    }

    try {
      print('Attempting to get signed URL for: $photoUrl');

      // Try to get signed URL
      final signedUrl = await SupabaseConfig.client.storage
          .from('report_picture')
          .createSignedUrl(photoUrl, 3600);

      print('Successfully generated signed URL: $signedUrl');
      return signedUrl;
    } catch (e) {
      print('Error getting signed URL: $e');

      // Try public URL as fallback
      try {
        final publicUrl = SupabaseConfig.client.storage
            .from('report_picture')
            .getPublicUrl(photoUrl);

        print('Using public URL instead: $publicUrl');
        return publicUrl;
      } catch (e2) {
        print('Error getting public URL: $e2');
        return null;
      }
    }
  }

  Future<void> _showReportDetails(Map<String, dynamic> report) async {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          Center(child: CircularProgressIndicator(color: AppTheme.redColor)),
    );

    String? imageUrl = await _getImageUrl(report['photo_url']);

    if (!mounted) return;

    // Close loading dialog
    Navigator.pop(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ListView(
            controller: controller,
            padding: EdgeInsets.all(24),
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Report Details',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Status and Priority
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(report['status']).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _getStatusColor(report['status']),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(report['status']),
                          size: 16,
                          color: _getStatusColor(report['status']),
                        ),
                        SizedBox(width: 6),
                        Text(
                          report['status'].toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(report['status']),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getPriorityColor(
                        report['priority'],
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _getPriorityLabel(report['priority']),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _getPriorityColor(report['priority']),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Issue Type
              _buildDetailRow(
                icon: Icons.category,
                label: 'Issue Type',
                value: _getIssueTypeLabel(report['issue_type']),
              ),
              SizedBox(height: 16),

              // Bike Number
              _buildDetailRow(
                icon: Icons.pedal_bike,
                label: 'Bike Number',
                value: report['bike_number'] ?? 'N/A',
              ),
              SizedBox(height: 16),

              // Created At
              _buildDetailRow(
                icon: Icons.access_time,
                label: 'Reported',
                value: _formatDateTime(report['created_at']),
              ),
              SizedBox(height: 20),

              // Description
              Text(
                'Description',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              SizedBox(height: 8),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  report['description'] ?? 'No description',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.darkColor.withOpacity(0.8),
                    height: 1.5,
                  ),
                ),
              ),

              // Photo
              if (report['photo_url'] != null &&
                  report['photo_url'].toString().isNotEmpty) ...[
                SizedBox(height: 20),
                Text(
                  'Photo',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 8),
                imageUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              height: 200,
                              child: Center(
                                child: CircularProgressIndicator(
                                  value:
                                      loadingProgress.expectedTotalBytes != null
                                      ? loadingProgress.cumulativeBytesLoaded /
                                            loadingProgress.expectedTotalBytes!
                                      : null,
                                  color: AppTheme.redColor,
                                ),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            print('Image loading error: $error');
                            return Container(
                              height: 200,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                    size: 48,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Failed to load image',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      )
                    : Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.image_not_supported,
                              color: Colors.grey,
                              size: 48,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Image not available',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
              ],

              // Admin Notes
              if (report['admin_notes'] != null &&
                  report['admin_notes'].toString().isNotEmpty) ...[
                SizedBox(height: 20),
                Text(
                  'Admin Response',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.greenLightColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.greenLightColor.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    report['admin_notes'],
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.darkColor.withOpacity(0.8),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.greenLightColor, size: 20),
        SizedBox(width: 12),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 14,
            color: AppTheme.darkColor.withOpacity(0.6),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.darkColor,
            ),
          ),
        ),
      ],
    );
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
          'Report History',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.darkColor),
            onPressed: _loadReports,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: AppTheme.redColor))
          : _errorMessage != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 64, color: AppTheme.redColor),
                  SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    style: TextStyle(
                      fontSize: 16,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                  SizedBox(height: 16),
                  ElevatedButton(onPressed: _loadReports, child: Text('Retry')),
                ],
              ),
            )
          : _reports.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.report_off,
                    size: 80,
                    color: AppTheme.darkColor.withOpacity(0.3),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'No reports yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Your submitted reports will appear here',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.darkColor.withOpacity(0.5),
                    ),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              color: AppTheme.redColor,
              onRefresh: _loadReports,
              child: ListView.builder(
                padding: EdgeInsets.all(16),
                itemCount: _reports.length,
                itemBuilder: (context, index) {
                  final report = _reports[index];
                  return _buildReportCard(report);
                },
              ),
            ),
    );
  }

  Widget _buildReportCard(Map<String, dynamic> report) {
    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () => _showReportDetails(report),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with status
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(report['status']).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _getStatusColor(report['status']),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(report['status']),
                          size: 14,
                          color: _getStatusColor(report['status']),
                        ),
                        SizedBox(width: 4),
                        Text(
                          report['status'].toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(report['status']),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getPriorityColor(
                        report['priority'],
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _getPriorityLabel(report['priority']),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _getPriorityColor(report['priority']),
                      ),
                    ),
                  ),
                  Spacer(),
                  Text(
                    _formatDateTime(report['created_at']),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.5),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Issue type
              Text(
                _getIssueTypeLabel(report['issue_type']),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              SizedBox(height: 8),

              // Description preview
              Text(
                report['description'] ?? 'No description',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.darkColor.withOpacity(0.7),
                  height: 1.4,
                ),
              ),
              SizedBox(height: 12),

              // Bike number and photo indicator
              Row(
                children: [
                  Icon(
                    Icons.pedal_bike,
                    size: 16,
                    color: AppTheme.greenLightColor,
                  ),
                  SizedBox(width: 6),
                  Text(
                    report['bike_number'] ?? 'N/A',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                  ),
                  if (report['photo_url'] != null &&
                      report['photo_url'].toString().isNotEmpty) ...[
                    SizedBox(width: 12),
                    Icon(
                      Icons.photo_camera,
                      size: 16,
                      color: AppTheme.greenLightColor,
                    ),
                  ],
                  Spacer(),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 14,
                    color: AppTheme.darkColor.withOpacity(0.3),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
