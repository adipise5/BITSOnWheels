// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:bitsonwheelsv1/services/auth_service.dart';
import 'package:bitsonwheelsv1/screens/add_bike_screen.dart';
import 'package:bitsonwheelsv1/services/bike_service.dart';
import 'package:bitsonwheelsv1/services/booking_service.dart';
import 'package:bitsonwheelsv1/services/review_service.dart';
import 'package:bitsonwheelsv1/screens/profile_screen.dart';
import 'package:bitsonwheelsv1/models/bike.dart';
import 'package:cached_network_image/cached_network_image.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = All, 1 = My Listings, 2 = Accepted Requests
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
  }

  Future<String?> _getUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists) {
        return doc.data()?['name'] ?? user.email; // fallback to email if name missing
      }
    } catch (e) {
      debugPrint('Error fetching user name: $e');
    }
    return user.email;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _bikesStream({String? ownerId}) {
    final col = FirebaseFirestore.instance.collection('bicycles');
    Query<Map<String, dynamic>> q = col;
    if (ownerId != null && ownerId.isNotEmpty) {
      q = q.where('ownerId', isEqualTo: ownerId);
    }
    q = q.orderBy('createdAt', descending: true);
    return q.snapshots();
  }

  /// Stream of all booking requests where current user is the owner
  Stream<QuerySnapshot<Map<String, dynamic>>> _acceptedRequestsStream(String ownerId) {
    return FirebaseFirestore.instance
        .collection('bookings')
        .where('ownerId', isEqualTo: ownerId)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Widget _bikeCard(BuildContext context, DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    final images = (d['images'] ?? []) as List<dynamic>;
    final thumb = images.isNotEmpty ? images.first as String : '';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          InkWell(
            onTap: () {
              // Navigate to details page for this bike
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BikeDetailsPage(bikeId: doc.id),
                ),
              );
            },
            child: Row(
              children: [
                // Thumbnail
                Container(
                  width: 120,
                  height: 100,
                  color: Colors.grey[200],
                  child: thumb.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: thumb,
                          fit: BoxFit.cover,
                          width: 120,
                          height: 100,
                          placeholder: (c, u) => Container(color: Colors.grey[200]),
                          errorWidget: (c, u, e) => const Icon(Icons.broken_image),
                        )
                      : const Icon(Icons.directions_bike, size: 48, color: Colors.grey),
                ),
                const SizedBox(width: 12),
                // Info
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d['title'] ?? 'Untitled', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(Icons.currency_rupee, size: 14, color: Colors.grey[700]),
                                      Text(
                                        '${(d['hourlyRate'] ?? 0).toString()}/hr',
                                        style: TextStyle(fontWeight: FontWeight.w500, color: Colors.grey[700]),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(d['locationText'] ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 8),
                        // Rating display from reviews collection
                        StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('reviews')
                              .where('bikeId', isEqualTo: doc.id)
                              .snapshots(),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return const SizedBox.shrink();
                            }

                            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                              return Row(
                                children: [
                                  ...List.generate(5, (i) => Icon(Icons.star_outline, size: 16, color: Colors.grey[300])),
                                  const SizedBox(width: 6),
                                  Text('No ratings', style: TextStyle(fontSize: 12, color: Colors.grey[400])),
                                ],
                              );
                            }

                            final reviews = snapshot.data!.docs;
                            double totalRating = 0;
                            for (var review in reviews) {
                              final rating = (review.data() as Map<String, dynamic>)['rating'] as num;
                              totalRating += rating.toDouble();
                            }
                            final avgRating = totalRating / reviews.length;

                            return Row(
                              children: [
                                ...List.generate(5, (i) {
                                  if (i < avgRating.floor()) {
                                    return Icon(Icons.star, size: 16, color: Colors.amber);
                                  } else if (i < avgRating) {
                                    return Icon(Icons.star_half, size: 16, color: Colors.amber);
                                  } else {
                                    return Icon(Icons.star_outline, size: 16, color: Colors.amber);
                                  }
                                }),
                                const SizedBox(width: 6),
                                Text('${avgRating.toStringAsFixed(1)} (${reviews.length})', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          // Top-right tag: Own cycle OR Booked/Unbooked
          Positioned(
            top: 8,
            right: 8,
            child: Builder(builder: (context) {
              final ownerId = (d['ownerId'] as String?) ?? '';
              final currentUid = FirebaseAuth.instance.currentUser?.uid;
              final rawStatus = (d['status'] as String?) ?? 'available';
              
              String displayStatus;
              Color statusColor;
              
              switch (rawStatus.toLowerCase()) {
                case 'rented':
                case 'active':
                case 'booked':
                  displayStatus = 'Rented';
                  statusColor = Colors.orange;
                  break;
                case 'available':
                default:
                  displayStatus = 'Available';
                  statusColor = Colors.green;
                  break;
              }

              if (ownerId.isNotEmpty && ownerId == currentUid) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.blue),
                      ),
                      child: const Text('My cycle', style: TextStyle(color: Colors.blue, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusColor),
                      ),
                      child: Text(displayStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                );
              }

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor),
                ),
                child: Text(displayStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
              );
            }),
          ),
        ],
      ),
    );
  }


  

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        leading: GestureDetector(
          onTap: () {
            showDialog(
              context: context,
              builder: (ctx) => Dialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: SizedBox(
                  width: 340,
                  height: 520,
                  child: ProfileScreen(),
                ),
              ),
            );
          },
          child: CircleAvatar(
            backgroundColor: Colors.grey[200],
            child: const Icon(Icons.person, color: Colors.deepOrange),
          ),
        ),
        title: const Text('BITSOnWheels'),
        actions: [
          // Add bike action
          IconButton(
            onPressed: () {
              Navigator.pushNamed(context, AddBikeScreen.routeName);
            },
            icon: const Icon(Icons.pedal_bike_outlined),
            tooltip: 'Add Bike',
          ),
          // Logout button
          IconButton(
            onPressed: () async {
              await AuthService().signOut();
              Navigator.pushReplacementNamed(context, '/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
          ),
        ],
      ),
      body: FutureBuilder<String?>(
        future: _getUserName(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final name = snapshot.data ?? 'User';

          return Column(
            children: [
              // Header: welcome + toggle
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Welcome, $name', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 8),
                    // Toggle: All / My Listings / Accepted Requests
                    ToggleButtons(
                      isSelected: [
                        _selectedTabIndex == 0,
                        _selectedTabIndex == 1,
                        _selectedTabIndex == 2,
                      ],
                      onPressed: (index) {
                        setState(() {
                          _selectedTabIndex = index;
                        });
                      },
                      children: const [
                        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('All')),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('My Listings')),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('Accepted Requests')),
                      ],
                    ),
                  ],
                ),
              ),

              // Buttons row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, AddBikeScreen.routeName);
                        },
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Add Bicycle'),
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, '/book_bike');
                        },
                        icon: const Icon(Icons.directions_bike_outlined),
                        label: const Text('Browse'),
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), backgroundColor: Colors.green),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Bike list (stream)
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _selectedTabIndex == 2 && currentUid != null
            ? _acceptedRequestsStream(currentUid)
            : _bikesStream(ownerId: _selectedTabIndex == 1 ? currentUid : null),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text('Error: ${snapshot.error}'));
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = snapshot.data?.docs ?? [];

                    // If Accepted Requests tab selected, we are streaming bookings, so render booking cards
                    if (_selectedTabIndex == 2) {
                      if (docs.isEmpty) {
                        return const Center(child: Text('No booking requests yet.'));
                      }

                      return ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (ctx, i) {
                          final bookingDoc = docs[i];
                          final booking = bookingDoc.data();
                          final bikeId = booking['bikeId'] as String? ?? '';
                          final renterId = booking['renterId'] as String? ?? '';
                          final start = (booking['startTime'] as Timestamp?)?.toDate();
                          final end = (booking['endTime'] as Timestamp?)?.toDate();

                          return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                            future: FirebaseFirestore.instance.collection('bicycles').doc(bikeId).get(),
                            builder: (c, bikeSnap) {
                              final bikeData = bikeSnap.hasData && bikeSnap.data!.exists ? bikeSnap.data!.data() : null;
                              final title = bikeData != null ? (bikeData['title'] as String? ?? 'Untitled') : 'Bike removed';

                              final status = booking['status'] as String? ?? 'unknown';
                              Color statusColor;
                              switch (status) {
                                case 'requested':
                                  statusColor = Colors.orange;
                                  break;
                                case 'accepted':
                                case 'active':
                                  statusColor = Colors.green;
                                  break;
                                case 'rejected':
                                  statusColor = Colors.red;
                                  break;
                                case 'finished':
                                  statusColor = Colors.blue;
                                  break;
                                default:
                                  statusColor = Colors.grey;
                              }

                              final price = booking['price'] as num? ?? 0;
                              final formattedStatus = status[0].toUpperCase() + status.substring(1);

                              return Card(
                                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ListTile(
                                      title: Row(
                                        children: [
                                          Expanded(child: Text(title)),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: statusColor.withOpacity(0.1),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: statusColor),
                                            ),
                                            child: Text(
                                              formattedStatus,
                                              style: TextStyle(
                                                color: statusColor,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 8),
                                          if (start != null && end != null) ...[
                                            Row(
                                              children: [
                                                const Icon(Icons.access_time, size: 16, color: Colors.grey),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    '${start.day}/${start.month}/${start.year} ${start.hour.toString().padLeft(2,'0')}:${start.minute.toString().padLeft(2,'0')} → ${end.hour.toString().padLeft(2,'0')}:${end.minute.toString().padLeft(2,'0')}',
                                                    style: const TextStyle(color: Colors.black87),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                          ],
                                          Row(
                                            children: [
                                              const Icon(Icons.person_outline, size: 16, color: Colors.grey),
                                              const SizedBox(width: 4),
                                              Expanded(
                                                child: Text(
                                                  booking['renterName'] ?? renterId,
                                                  style: const TextStyle(color: Colors.black87),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Icon(Icons.currency_rupee, size: 16, color: Colors.grey),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${price.toStringAsFixed(2)}',
                                                style: const TextStyle(color: Colors.black87),
                                              ),
                                            ],
                                          ),
                                          if (status == 'requested') ...[
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                TextButton(
                                                  onPressed: () async {
                                                    try {
                                                      await FirebaseFirestore.instance
                                                          .collection('bookings')
                                                          .doc(bookingDoc.id)
                                                          .update({
                                                        'status': 'rejected',
                                                        'updatedAt': FieldValue.serverTimestamp(),
                                                      });
                                                      
                                                      // Notify renter
                                                      await FirebaseFirestore.instance
                                                          .collection('users')
                                                          .doc(renterId)
                                                          .collection('notifications')
                                                          .add({
                                                        'title': 'Booking Declined',
                                                        'body': 'Your booking request for "$title" was declined.',
                                                        'type': 'bookingRejected',
                                                        'metadata': {'bookingId': bookingDoc.id, 'bikeId': bikeId},
                                                        'read': false,
                                                        'createdAt': FieldValue.serverTimestamp(),
                                                      });
                                                    } catch (e) {
                                                      if (mounted) {
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(content: Text('Error: $e')),
                                                        );
                                                      }
                                                    }
                                                  },
                                                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                                                  child: const Text('Reject'),
                                                ),
                                                const SizedBox(width: 8),
                                                ElevatedButton(
                                                  onPressed: () async {
                                                    try {
                                                      await FirebaseFirestore.instance
                                                          .collection('bookings')
                                                          .doc(bookingDoc.id)
                                                          .update({
                                                        'status': 'accepted',
                                                        'updatedAt': FieldValue.serverTimestamp(),
                                                      });
                                                      
                                                      // Notify renter
                                                      await FirebaseFirestore.instance
                                                          .collection('users')
                                                          .doc(renterId)
                                                          .collection('notifications')
                                                          .add({
                                                        'title': 'Booking Accepted! 🎉',
                                                        'body': 'Your booking for "$title" has been confirmed!',
                                                        'type': 'bookingAccepted',
                                                        'metadata': {'bookingId': bookingDoc.id, 'bikeId': bikeId},
                                                        'read': false,
                                                        'createdAt': FieldValue.serverTimestamp(),
                                                      });
                                                    } catch (e) {
                                                      if (mounted) {
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(content: Text('Error: $e')),
                                                        );
                                                      }
                                                    }
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.green,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: const Text('Accept'),
                                                ),
                                              ],
                                            ),
                                          ] else if (status == 'accepted') ...[
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                ElevatedButton(
                                                  onPressed: () async {
                                                    try {
                                                      // Record real start time
                                                      final now = DateTime.now();
                                                      await FirebaseFirestore.instance
                                                          .collection('bookings')
                                                          .doc(bookingDoc.id)
                                                          .update({
                                                        'status': 'active',
                                                        'startRideTime': now,
                                                        'updatedAt': FieldValue.serverTimestamp(),
                                                      });
                                                      // Notify renter
                                                      await FirebaseFirestore.instance
                                                          .collection('users')
                                                          .doc(renterId)
                                                          .collection('notifications')
                                                          .add({
                                                        'title': 'Ride Started',
                                                        'body': 'Your ride for "$title" has started. Enjoy!',
                                                        'type': 'bookingStarted',
                                                        'metadata': {'bookingId': bookingDoc.id, 'bikeId': bikeId},
                                                        'read': false,
                                                        'createdAt': FieldValue.serverTimestamp(),
                                                      });
                                                    } catch (e) {
                                                      if (mounted) {
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(content: Text('Error: $e')),
                                                        );
                                                      }
                                                    }
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.blue,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: const Text('Start Ride'),
                                                ),
                                              ],
                                            ),
                                          ] else if (status == 'active') ...[
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                ElevatedButton(
                                                  onPressed: () async {
                                                    try {
                                                      // Record real end time
                                                      final now = DateTime.now();
                                                      final bookingSnap = await FirebaseFirestore.instance.collection('bookings').doc(bookingDoc.id).get();
                                                      final bookingData = bookingSnap.data() ?? {};
                                                      final startRideTime = bookingData['startRideTime'] != null ? (bookingData['startRideTime'] as Timestamp).toDate() : null;
                                                      final requestedEndTime = bookingData['endTime'] != null ? (bookingData['endTime'] as Timestamp).toDate() : null;
                                                      final hourlyRate = bikeData != null ? (bikeData['hourlyRate'] as num? ?? 0).toDouble() : 0.0;
                                                      double totalCharge = 0;
                                                      double extraCharge = 0;
                                                      int requestedHours = 1;
                                                      if (startRideTime != null && now.isAfter(startRideTime)) {
                                                        final actualHours = now.difference(startRideTime).inMinutes / 60.0;
                                                        if (requestedEndTime != null && requestedEndTime.isAfter(startRideTime)) {
                                                          requestedHours = requestedEndTime.difference(startRideTime).inHours;
                                                        }
                                                        if (actualHours > requestedHours) {
                                                          extraCharge = hourlyRate * 0.5 * (actualHours - requestedHours);
                                                        }
                                                        totalCharge = hourlyRate * actualHours + extraCharge;
                                                      }
                                                      await FirebaseFirestore.instance
                                                          .collection('bookings')
                                                          .doc(bookingDoc.id)
                                                          .update({
                                                        'status': 'finished',
                                                        'endRideTime': now,
                                                        'actualHours': startRideTime != null ? (now.difference(startRideTime).inMinutes / 60.0) : null,
                                                        'totalCharge': totalCharge,
                                                        'extraCharge': extraCharge,
                                                        'updatedAt': FieldValue.serverTimestamp(),
                                                      });
                                                      // Make the cycle available again
                                                      await FirebaseFirestore.instance
                                                          .collection('bicycles')
                                                          .doc(bikeId)
                                                          .update({
                                                        'status': 'available',
                                                        'updatedAt': FieldValue.serverTimestamp(),
                                                      });
                                                      // Notify renter
                                                      await FirebaseFirestore.instance
                                                          .collection('users')
                                                          .doc(renterId)
                                                          .collection('notifications')
                                                          .add({
                                                        'title': 'Ride Finished',
                                                        'body': 'Your ride for "$title" has finished. Please rate your experience! Total charge: ₹${totalCharge.toStringAsFixed(2)}',
                                                        'type': 'bookingEnded',
                                                        'metadata': {
                                                          'bookingId': bookingDoc.id,
                                                          'bikeId': bikeId,
                                                          'title': title,
                                                          'actualHours': startRideTime != null ? (now.difference(startRideTime).inMinutes / 60.0) : null,
                                                          'totalCharge': totalCharge,
                                                          'extraCharge': extraCharge,
                                                        },
                                                        'read': false,
                                                        'createdAt': FieldValue.serverTimestamp(),
                                                      });
                                                    } catch (e) {
                                                      if (mounted) {
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(content: Text('Error: $e')),
                                                        );
                                                      }
                                                    }
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.orange,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: const Text('End Ride'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                      onTap: () {
                                        // open bike details
                                        Navigator.push(context, MaterialPageRoute(builder: (_) => BikeDetailsPage(bikeId: bikeId)));
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      );
                    }

                    // Bikes list for All and My Listings
                    if (docs.isEmpty) {
                      return Center(
                        child: Text(_selectedTabIndex == 1 ? 'You have no listings yet.\nTap "Add Bicycle" to create one.' : 'No bicycles listed yet.'),
                      );
                    }

                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (ctx, i) {
                        final doc = docs[i];
                        return _bikeCard(context, doc);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Simple page to show full bike details (fetches document by id).
/// This page shows Edit/Delete if the current user owns the bike, and
/// wires Edit -> AddBikeScreen (edit mode), Delete -> BikeService.deleteBike(...)
class BikeDetailsPage extends StatefulWidget {
  final String bikeId;
  const BikeDetailsPage({super.key, required this.bikeId});

  @override
  State<BikeDetailsPage> createState() => _BikeDetailsPageState();
}

class _BikeDetailsPageState extends State<BikeDetailsPage> {
  final BikeService _bikeService = BikeService();
  bool _loading = true;
  Map<String, dynamic>? _data;
  String? _error;
  bool _deleting = false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final doc = await FirebaseFirestore.instance.collection('bicycles').doc(widget.bikeId).get();
      if (!doc.exists) {
        setState(() {
          _error = 'Bike not found';
          _loading = false;
        });
        return;
      }
      setState(() {
        _data = doc.data();
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _fetchOwnerRating(String ownerId) async {
    final reviewService = ReviewService();
    final rating = await reviewService.getAverageRatingForOwner(ownerId);
    final count = await reviewService.getReviewCountForOwner(ownerId);
    return {'rating': rating, 'count': count};
  }

  Future<String?> _getStoredBikeStatus(String bikeId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('bicycles')
          .doc(bikeId)
          .get();
      
      if (doc.exists) {
        return doc.data()?['status'] as String?;
      }
      return null;
    } catch (e) {
      print('Error getting bike status: $e');
      return null;
    }
  }

  Future<void> _updateBikeStatus(String newStatus) async {
    try {
      // Convert 'unbooked' to 'available' when saving to database
      final statusToSave = newStatus == 'unbooked' ? 'available' : newStatus;
      await FirebaseFirestore.instance
          .collection('bicycles')
          .doc(widget.bikeId)
          .update({'status': statusToSave});
      
      setState(() {
        _data?['status'] = statusToSave;
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status updated to: $newStatus')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update status: $e')),
      );
    }
  }

  Future<void> _onDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete listing?'),
        content: const Text('Deleting this listing is permanent. Do you want to continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _deleting = true;
    });

    try {
      await _bikeService.deleteBike(bikeId: widget.bikeId, deleteImagesFromStorage: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bike deleted')));
      Navigator.of(context).pop(); // close details page
    } catch (e) {
      setState(() {
        _deleting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bike details')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bike details')),
        body: Center(child: Text('Error: $_error')),
      );
    }

    final d = _data ?? {};
    final images = (d['images'] ?? []) as List<dynamic>;
    final ownerId = (d['ownerId'] as String?) ?? '';
    final title = (d['title'] as String?) ?? 'Untitled';
    final desc = (d['description'] as String?) ?? '';
    final locationText = (d['locationText'] as String?) ?? '-';
    final hourlyRate = (d['hourlyRate'] is num) ? (d['hourlyRate'] as num).toDouble() : 0.0;
    final contact = (d['contactNumber'] as String?) ?? '';
    final ownerName = (d['ownerName'] as String?) ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (images.isNotEmpty)
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: PageView.builder(
                    itemCount: images.length,
                    itemBuilder: (c, i) {
                      final url = images[i] as String;
                      return CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        placeholder: (c, u) => Container(color: Colors.grey[200]),
                        errorWidget: (c, u, e) => Container(color: Colors.grey[200], child: const Icon(Icons.broken_image)),
                      );
                    },
                  ),
                )
              else
                Container(
                  height: 220,
                  color: Colors.grey[200],
                  child: const Center(child: Icon(Icons.directions_bike, size: 72)),
                ),
              const SizedBox(height: 12),
              Text('Owner: $ownerName', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('Location: $locationText'),
              const SizedBox(height: 6),
              Text('Rate: ₹${hourlyRate.toString()} / hour', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              // Bike Status - Only show if owner has set it explicitly
              FutureBuilder<String?>(
                future: _getStoredBikeStatus(widget.bikeId),
                builder: (context, snapshot) {
                  if (snapshot.hasData && snapshot.data != null) {
                    final status = snapshot.data!;
                    final isBooked = status == 'booked';
                    
                    // Show editable dropdown only for owner
                    if (currentUid != null && ownerId == currentUid) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isBooked ? Colors.red[50] : Colors.green[50],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isBooked ? Colors.red : Colors.green,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isBooked ? Icons.lock : Icons.check_circle,
                                  color: isBooked ? Colors.red : Colors.green,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Status: ${status[0].toUpperCase()}${status.substring(1)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isBooked ? Colors.red[700] : Colors.green[700],
                                  ),
                                ),
                              ],
                            ),
                            DropdownButton<String>(
                              value: status == 'available' ? 'unbooked' : status,
                              items: const [
                                DropdownMenuItem(value: 'booked', child: Text('Booked')),
                                DropdownMenuItem(value: 'unbooked', child: Text('Unbooked')),
                              ],
                              onChanged: (newStatus) {
                                if (newStatus != null && newStatus != status) {
                                  _updateBikeStatus(newStatus);
                                }
                              },
                              underline: const SizedBox(),
                              isDense: true,
                            ),
                          ],
                        ),
                      );
                    }
                    
                    // Show read-only status for non-owners
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isBooked ? Colors.red[100] : Colors.green[100],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isBooked ? Colors.red : Colors.green,
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isBooked ? Icons.lock : Icons.check_circle,
                            color: isBooked ? Colors.red : Colors.green,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Status: ${status[0].toUpperCase()}${status.substring(1)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isBooked ? Colors.red[700] : Colors.green[700],
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
              const SizedBox(height: 12),
              // Owner rating
              FutureBuilder<Map<String, dynamic>>(
                future: _fetchOwnerRating(ownerId),
                builder: (context, snapshot) {
                  if (snapshot.hasData) {
                    final data = snapshot.data!;
                    final rating = data['rating'] as double;
                    final count = data['count'] as int;
                    if (rating > 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            ...List.generate(5, (i) {
                              return Icon(
                                Icons.star,
                                size: 18,
                                color: i < rating ? Colors.amber : Colors.grey[300],
                              );
                            }),
                            const SizedBox(width: 8),
                            Text(
                              '$rating ($count reviews)',
                              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                            ),
                          ],
                        ),
                      );
                    }
                  }
                  return const SizedBox.shrink();
                },
              ),
              Text(desc),
              const SizedBox(height: 16),
              Text('Contact: $contact'),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        int hours = 1;
                        double rate = hourlyRate;
                        double totalCost = rate;
                        await showDialog(
                          context: context,
                          builder: (dialogCtx) {
                            return StatefulBuilder(
                              builder: (context, setState) {
                                return AlertDialog(
                                  title: const Text('Book Bicycle'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Enter number of hours:'),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextFormField(
                                              initialValue: hours.toString(),
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                              ),
                                              onChanged: (val) {
                                                final parsed = int.tryParse(val);
                                                if (parsed != null && parsed > 0) {
                                                  setState(() {
                                                    hours = parsed;
                                                    totalCost = rate * hours;
                                                  });
                                                }
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      Text('Total cost: ₹${totalCost.toStringAsFixed(2)}'),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.of(dialogCtx).pop(),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () async {
                                        try {
                                          await BookingService().requestBooking(
                                            bikeId: widget.bikeId,
                                            startTime: DateTime.now(),
                                            endTime: DateTime.now().add(Duration(hours: hours)),
                                            price: totalCost,
                                          );
                                          Navigator.of(dialogCtx).pop();
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Booking request sent!')),
                                          );
                                        } catch (e) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Failed to request booking: $e')),
                                          );
                                        }
                                      },
                                      child: const Text('Confirm Booking'),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        );
                      },
                      icon: const Icon(Icons.request_page),
                      label: const Text('Request Booking'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (currentUid != null && ownerId == currentUid) ...[
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          // Open the AddBikeScreen in edit mode by passing a Bike model
                          final bikeModel = Bike(
                            id: widget.bikeId,
                            ownerId: ownerId,
                            ownerName: ownerName,
                            title: title,
                            description: desc,
                            locationText: locationText,
                            hourlyRate: hourlyRate,
                            images: images.map((e) => e as String).toList(),
                            contactNumber: contact,
                          );

                          final updatedId = await Navigator.push<String?>(
                            context,
                            MaterialPageRoute(builder: (_) => AddBikeScreen(bike: bikeModel)),
                          );

                          if (updatedId != null && updatedId.isNotEmpty) {
                            // reload details
                            await _load();
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bike updated')));
                          }
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: _deleting ? null : _onDelete,
                        icon: const Icon(Icons.delete),
                        label: _deleting ? const Text('Deleting...') : const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
