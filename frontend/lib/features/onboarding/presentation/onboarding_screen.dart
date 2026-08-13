import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingScreen extends StatefulWidget {
  final String uid; // Fallback Clerk User ID
  final String backendUrl; // Base API URL

  const OnboardingScreen({
    Key? key,
    required this.uid,
    required this.backendUrl,
  }) : super(key: key);

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _currentStep = 1;

  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _medicationController = TextEditingController();
  final TextEditingController _frequencyController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();

  final List<String> _availableConditions = [
    "Diabetes",
    "Heart condition",
    "Blood pressure",
    "None of these",
  ];

  final Set<String> _selectedConditions = {};
  bool _isLoading = false;

  @override
  void dispose() {
    _ageController.dispose();
    _medicationController.dispose();
    _frequencyController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  void _toggleCondition(String condition) {
    setState(() {
      if (condition == "None of these") {
        _selectedConditions.clear();
        _selectedConditions.add("None of these");
      } else {
        _selectedConditions.remove("None of these");
        if (_selectedConditions.contains(condition)) {
          _selectedConditions.remove(condition);
        } else {
          _selectedConditions.add(condition);
        }
      }
    });
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() {
        _timeController.text = picked.format(context);
      });
    }
  }

  void _onContinuePressed() {
    if (_currentStep < 3) {
      if (_currentStep == 1 && _ageController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please enter your age")),
        );
        return;
      }
      setState(() {
        _currentStep++;
      });
    } else {
      _submitOnboarding();
    }
  }

  void _onBackPressed() {
    if (_currentStep > 1) {
      setState(() {
        _currentStep--;
      });
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _submitOnboarding() async {
    // 1. Fetch current live Clerk User ID dynamically
    final clerkAuth = ClerkAuth.of(context);
    String? liveUid = clerkAuth.user?.id ?? widget.uid;
    if (liveUid.isEmpty) {
      liveUid = widget.uid; // Fallback to passed prop if available
    }

    if (liveUid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Invalid user session. Please log in again.")),
      );
      return;
    }

    setState(() => _isLoading = true);

    // 2. Build explicit JSON payload matching backend schema
    final payload = {
      "uid": liveUid,
      "age": int.tryParse(_ageController.text.trim()) ?? 0,
      "medical_conditions": _selectedConditions.toList(),
      "medication": {
        "name": _medicationController.text.trim().isEmpty
            ? null
            : _medicationController.text.trim(),
        "frequency": _frequencyController.text.trim().isEmpty
            ? null
            : _frequencyController.text.trim(),
        "reminder_time": _timeController.text.trim().isEmpty
            ? null
            : _timeController.text.trim(),
      },
      "onboarding_completed": true,
    };

    try {
      final String cleanBaseUrl = widget.backendUrl.endsWith('/')
          ? widget.backendUrl.substring(0, widget.backendUrl.length - 1)
          : widget.backendUrl;

      debugPrint("🚀 Submitting Onboarding Payload for UID: $liveUid");

      final response = await http.post(
        Uri.parse("$cleanBaseUrl/api/users/onboard"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        // Cache onboarding state locally so user doesn't see questions again
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('onboarding_completed_$liveUid', true);
        await prefs.setString('active_user_uid', liveUid);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Onboarding completed successfully!")),
        );
        Navigator.of(context).pushReplacementNamed('/home');
      } else {
        throw Exception("Server returned status: ${response.statusCode}");
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error saving onboarding details: $e")),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.shield, color: Color(0xFF00C853)),
                  SizedBox(width: 8),
                  Text(
                    "GuardianSync",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Step Progress Bar
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 4,
                      color: _currentStep >= 1 ? const Color(0xFF00C853) : Colors.grey[800],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 4,
                      color: _currentStep >= 2 ? const Color(0xFF00C853) : Colors.grey[800],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 4,
                      color: _currentStep >= 3 ? const Color(0xFF00C853) : Colors.grey[800],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              Expanded(
                child: SingleChildScrollView(
                  child: _buildCurrentStepContent(),
                ),
              ),

              Row(
                children: [
                  TextButton(
                    onPressed: _onBackPressed,
                    child: const Text("Back", style: TextStyle(color: Colors.grey)),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _onContinuePressed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : Text(
                            _currentStep == 3 ? "Finish" : "Continue",
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case 1:
        return _buildStep1Age();
      case 2:
        return _buildStep2MedicalConditions();
      case 3:
        return _buildStep3Medications();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStep1Age() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Question 1 of 3", style: TextStyle(color: Colors.grey[400], fontSize: 14)),
        const SizedBox(height: 8),
        const Text(
          "How old are you?",
          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          "This helps us calibrate check-in timing and understand your baseline activity.",
          style: TextStyle(color: Colors.grey[400], fontSize: 14),
        ),
        const SizedBox(height: 32),
        TextField(
          controller: _ageController,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: "Enter your age (e.g., 65)",
            hintStyle: TextStyle(color: Colors.grey[600]),
            filled: true,
            fillColor: const Color(0xFF1A1A1A),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[800]!),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2MedicalConditions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Question 2 of 3", style: TextStyle(color: Colors.grey[400], fontSize: 14)),
        const SizedBox(height: 8),
        const Text(
          "Do you have any\nmedical conditions?",
          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          "This helps us send the right medication reminders and share useful context with your emergency contacts.",
          style: TextStyle(color: Colors.grey[400], fontSize: 14),
        ),
        const SizedBox(height: 24),
        ..._availableConditions.map((condition) {
          final isSelected = _selectedConditions.contains(condition);
          return Padding(
            padding: const EdgeInsets.only(bottom: 12.0),
            child: InkWell(
              onTap: () => _toggleCondition(condition),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF003820) : const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF00C853) : Colors.grey[800]!,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected ? Icons.check_box : Icons.check_box_outline_blank,
                      color: isSelected ? const Color(0xFF00C853) : Colors.grey[600],
                    ),
                    const SizedBox(width: 12),
                    Text(
                      condition,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ],
    );
  }

  Widget _buildStep3Medications() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Question 3 of 3", style: TextStyle(color: Colors.grey[400], fontSize: 14)),
        const SizedBox(height: 8),
        const Text(
          "What medication\ndo you take?",
          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          "We'll remind you at each dose time. Add as many as you need — you can edit these later in Settings.",
          style: TextStyle(color: Colors.grey[400], fontSize: 14),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[850]!),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Medication name and dosage", style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 8),
              TextField(
                controller: _medicationController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: "e.g., Metformin, 500mg",
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  filled: true,
                  fillColor: const Color(0xFF0A0A0A),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey[800]!),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text("Frequency", style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 8),
              TextField(
                controller: _frequencyController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: "e.g., After breakfast & dinner",
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  filled: true,
                  fillColor: const Color(0xFF0A0A0A),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey[800]!),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text("Reminder time(s)", style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(height: 8),
              TextField(
                controller: _timeController,
                readOnly: true,
                onTap: () => _selectTime(context),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: "08:00 AM, 08:00 PM",
                  hintStyle: TextStyle(color: Colors.grey[600]),
                  filled: true,
                  fillColor: const Color(0xFF0A0A0A),
                  suffixIcon: const Icon(Icons.access_time, color: Colors.grey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey[800]!),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}