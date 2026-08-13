import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:http/http.dart' as http;

class ContactsScreen extends StatefulWidget {
  final String apiUrl;
  const ContactsScreen({super.key, required this.apiUrl});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isSyncing = false;
  bool _isLoading = true; // Added loading state indicator flag
  
  // 1️⃣ Changed to empty list so we pull actual live data cleanly from backend
  List<Map<String, String>> _contacts = [];

  @override
  void initState() {
    super.initState();
    // 2️⃣ Use post-frame callback to safely access the Inherited Widget context for Clerk
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchContactsFromBackend();
    });
  }

  // 3️⃣ Pull live sync record profiles from MongoDB/Firestore via FastAPI securely
  Future<void> _fetchContactsFromBackend() async {
    try {
      final userState = ClerkAuth.userOf(context);
      final String uid = userState?.id ?? 'test_user_ratik';

      debugPrint('Fetching trusted circle records from backend...');
      final response = await http.get(
        Uri.parse('${widget.apiUrl}/api/users/$uid'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 4)); // ⏱️ Don't let it hang forever!

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data != null && data['emergency_contacts'] != null) {
          final List<dynamic> backendContacts = data['emergency_contacts'];
          setState(() {
            _contacts = backendContacts.map((c) {
              // 💎 Safe string-casting conversion loop prevents parsing errors
              return {
                "name": (c['name'] ?? 'Unknown').toString(),
                "phone": (c['phone'] ?? '').toString()
              };
            }).toList();
          });
        }
      } else {
        debugPrint('Backend returned status code: ${response.statusCode}. User might be new.');
      }
    } catch (e) {
      debugPrint('Failed to reach backend during startup pull: $e');
    } finally {
      // Force the spinner to hide no matter what happens!
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _syncContactsToBackend(String uid, String? email, String? displayName) async {
    setState(() => _isSyncing = true);
    try {
      debugPrint('Syncing entire trusted circle list to Firestore via FastAPI...');

      final String finalUrl = '${widget.apiUrl}/api/users';
      // 🧪 Add this line here to verify the exact string layout:
      debugPrint('🎯 TARGET SYNC URL IS EXACTLY: ---> "$finalUrl"');
      
      final List<Map<String, String>> formattedContacts = _contacts.map((c) => {
        "name": (c["name"] ?? "").toString(),
        "phone": (c["phone"] ?? "").toString()
      }).toList();

      final response = await http.post(
        Uri.parse(finalUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uid': uid,
          'name': displayName ?? email ?? 'User',
          'email': email ?? 'user_$uid@guardiansync.com',
          'emergency_contacts': formattedContacts,
        }),
      ).timeout(const Duration(seconds: 4)); // ⏱️ Safety net to prevent infinite loops!

      if (response.statusCode == 200 || response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Trusted Circle synchronized successfully!')),
        );
      } else {
        debugPrint('Backend error status code: ${response.statusCode}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Server error code: ${response.statusCode}')),
        );
      }
    } catch (e) {
      debugPrint('Failed to reach backend during contacts sync: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ Network Timeout: Verify your backend server IP address.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userState = ClerkAuth.userOf(context);
    final String uid = userState?.id ?? 'test_user_ratik';
    
    final String email = 'user_$uid@guardiansync.com'; 
    final String displayName = 'GuardianSync User';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Contacts'),
        actions: [
          if (_isSyncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Trusted Circle',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'These contacts will be notified automatically if an emergency status is detected.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 20),
            
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Contact Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.phone),
              ),
            ),
            const SizedBox(height: 16),
            
            // ⚡ INTEGRATED INJECTED LOCATION: Input fields string validation and execution guard loops
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSyncing 
                  ? null // Disables button immediately if sync operation is running
                  : () {
                      final name = _nameController.text.trim();
                      final phone = _phoneController.text.trim();

                      // Form field validation guard
                      if (name.isEmpty || phone.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('⚠️ Name and Phone Number cannot be empty!')),
                        );
                        return;
                      }

                      if (phone.length < 10) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('⚠️ Please enter a valid phone number.')),
                        );
                        return;
                      }

                      setState(() {
                        _contacts.add({
                          "name": name,
                          "phone": phone,
                        });
                      });
                      
                      _nameController.clear();
                      _phoneController.clear();
                      
                      // FocusManager hides the soft keyboard smoothly upon submission
                      FocusManager.instance.primaryFocus?.unfocus();
                      
                      _syncContactsToBackend(uid, email, displayName);
                    },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: _isSyncing 
                    ? const SizedBox(
                        width: 20, 
                        height: 20, 
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.add),
                label: Text(_isSyncing ? 'Synchronizing Circle...' : 'Add to Trusted Circle'),
              ),
            ),
            const SizedBox(height: 24),
            
            const Text(
              'Current Contacts',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            
            // 4️⃣ Switch display based on initial network fetch state
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _contacts.isEmpty
                      ? const Center(child: Text('No emergency contacts added yet.'))
                      : ListView.builder(
                          itemCount: _contacts.length,
                          itemBuilder: (context, index) {
                            final contact = _contacts[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Colors.deepPurple,
                                  foregroundColor: Colors.white,
                                  child: Icon(Icons.shield_rounded),
                                ),
                                title: Text(contact['name'] ?? ''),
                                subtitle: Text(contact['phone'] ?? ''),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () {
                                    setState(() {
                                      _contacts.removeAt(index);
                                    });
                                    _syncContactsToBackend(uid, email, displayName);
                                  },
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}