import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final user = FirebaseAuth.instance.currentUser;
  final _phoneController = TextEditingController();
  final _bhawanController = TextEditingController();
  String? _selectedBhawan;
  String? _photoUrl;
  
  bool _loading = true;
  String? _name;
  String? _email;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final currentUser = user;
    if (currentUser == null) return;

    final doc = await FirebaseFirestore.instance.collection('users').doc(currentUser.uid).get();
    final data = doc.data() ?? {};
    setState(() {
      // Prefer Firestore 'name', fallback to Auth displayName, fallback to email
      _name = data['name'] ?? currentUser.displayName ?? currentUser.email ?? '';
      // Prefer Firestore 'email', fallback to Auth email
      _email = data['email'] ?? currentUser.email ?? '';
      _photoUrl = data['photoUrl'] as String?;
      _phoneController.text = data['phone'] ?? '';
      _selectedBhawan = data['bhawan'] as String?;
      _loading = false;
    });
  }

  Future<void> _saveProfile() async {
    final uid = user?.uid;
    if (uid == null) return;
    setState(() => _loading = true);
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'phone': _phoneController.text.trim(),
      'bhawan': _selectedBhawan ?? '',
    });
    setState(() {
      _loading = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: () {
                // TODO: Implement profile photo picker
              },
              child: CircleAvatar(
                radius: 48,
                backgroundImage: _photoUrl != null && _photoUrl!.isNotEmpty
                  ? NetworkImage(_photoUrl!)
                  : null,
                child: _photoUrl == null || _photoUrl!.isEmpty
                  ? const Icon(Icons.person, size: 48)
                  : null,
              ),
            ),
            const SizedBox(height: 12),
            Text(_name ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(_email ?? '', style: const TextStyle(fontSize: 15, color: Colors.grey)),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneController,
              enabled: true,
              decoration: const InputDecoration(labelText: 'Phone Number', prefixIcon: Icon(Icons.phone)),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            // Bhawan dropdown
            DropdownButtonFormField<String>(
              value: _selectedBhawan,
              decoration: const InputDecoration(labelText: 'Bhawan (Hostel)', prefixIcon: Icon(Icons.home)),
              items: const [
                DropdownMenuItem(value: 'Ashok', child: Text('Ashok Bhawan')),
                DropdownMenuItem(value: 'Bhagirath', child: Text('Bhagirath Bhawan')),
                DropdownMenuItem(value: 'Budh', child: Text('Budh Bhawan')),
                DropdownMenuItem(value: 'Gandhi', child: Text('Gandhi Bhawan')),
                DropdownMenuItem(value: 'Krishna', child: Text('Krishna Bhawan')),
                DropdownMenuItem(value: 'Malviya', child: Text('Malviya Bhawan')),
                DropdownMenuItem(value: 'Rana Pratap', child: Text('Rana Pratap Bhawan')),
                DropdownMenuItem(value: 'Ram', child: Text('Ram Bhawan')),
                DropdownMenuItem(value: 'Shankar', child: Text('Shankar Bhawan')),
                DropdownMenuItem(value: 'Vyas', child: Text('Vyas Bhawan')),
                DropdownMenuItem(value: 'Vishwakarma', child: Text('Vishwakarma Bhawan')),
                DropdownMenuItem(value: 'CV Raman', child: Text('CV Raman Bhawan')),
                DropdownMenuItem(value: 'Srinivasa Ramanujan', child: Text('Srinivasa Ramanujan Bhawan')),
                DropdownMenuItem(value: 'Meera', child: Text('Meera Bhawan')),
              ],
              onChanged: (v) {
                setState(() {
                  _selectedBhawan = v;
                  _bhawanController.text = v ?? '';
                });
              },
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saveProfile,
              child: const Text('Save Changes'),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            const Text('Your Listings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _UserListings(uid: user?.uid ?? ''),
          ],
        ),
      ),
    );
  }
}

class _UserListings extends StatelessWidget {
  final String uid;
  const _UserListings({required this.uid});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('bicycles').where('ownerId', isEqualTo: uid).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) return const Text('No listings yet.');
        return Column(
          children: docs.map((doc) {
            final d = doc.data() as Map<String, dynamic>;
            return ListTile(
              leading: d['images'] != null && (d['images'] as List).isNotEmpty
                ? Image.network((d['images'] as List).first, width: 40, height: 40, fit: BoxFit.cover)
                : const Icon(Icons.directions_bike),
              title: Text(d['title'] ?? 'Untitled'),
              subtitle: Text(d['locationText'] ?? '-'),
            );
          }).toList(),
        );
      },
    );
  }
}

// User Bookings removed from profile view
