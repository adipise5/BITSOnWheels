import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ActiveBookingsScreen extends StatelessWidget {
  const ActiveBookingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in to view active bookings')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Active Bookings')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('bookings')
            .where('renterId', isEqualTo: currentUser.uid)
            .where('status', whereIn: ['active', 'accepted'])
            .orderBy('startTime', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final bookings = snapshot.data?.docs ?? [];

          if (bookings.isEmpty) {
            return const Center(
              child: Text('No active bookings found'),
            );
          }

          return ListView.builder(
            itemCount: bookings.length,
            padding: const EdgeInsets.all(8),
            itemBuilder: (context, index) {
              final booking = bookings[index].data() as Map<String, dynamic>;
              final bikeId = booking['bikeId'] as String;
              final startTime = (booking['startTime'] as Timestamp).toDate();
              final endTime = (booking['endTime'] as Timestamp).toDate();
              final status = booking['status'] as String;
              
              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance.collection('bicycles').doc(bikeId).get(),
                builder: (context, bikeSnapshot) {
                  if (bikeSnapshot.connectionState == ConnectionState.waiting) {
                    return const Card(
                      child: ListTile(
                        title: LinearProgressIndicator(),
                      ),
                    );
                  }

                  final bikeData = bikeSnapshot.data?.data() as Map<String, dynamic>?;
                  final bikeTitle = bikeData?['title'] ?? 'Bike removed';
                  final locationText = bikeData?['locationText'] ?? 'Location unavailable';

                  return Card(
                    child: ListTile(
                      title: Text(bikeTitle),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text('Location: $locationText'),
                          const SizedBox(height: 4),
                          Text(
                            'Start: ${_formatDateTime(startTime)}\nEnd: ${_formatDateTime(endTime)}',
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _getStatusColor(status).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _getStatusColor(status)),
                            ),
                            child: Text(
                              status[0].toUpperCase() + status.substring(1),
                              style: TextStyle(
                                color: _getStatusColor(status),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      onTap: () {
                        // Navigate to booking details or bike details
                      },
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Colors.green;
      case 'accepted':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }
}
