import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/links.dart';
import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_theme.dart';

/// Sends feedback to the team. It goes through the website's checked
/// /api/feedback route (sign-in check, rate limit), and shows up on the
/// website's admin Feedback page.
class SendFeedbackScreen extends StatefulWidget {
  const SendFeedbackScreen({super.key});

  @override
  State<SendFeedbackScreen> createState() => _SendFeedbackScreenState();
}

class _SendFeedbackScreenState extends State<SendFeedbackScreen> {
  static const _categories = {
    'bug': 'Something\'s broken',
    'feature': 'Idea',
    'design': 'Looks & feel',
    'booking': 'Booking',
    'payment': 'Payment',
    'other': 'Other',
  };

  String _category = 'feature';
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.length < 5) {
      _snack('Please write a little more so we can understand.');
      return;
    }
    final token = supabase.auth.currentSession?.accessToken;
    if (token == null) {
      _snack('Please sign in again first.');
      return;
    }
    setState(() => _sending = true);
    try {
      final res = await http
          .post(
            Uri.parse('${SiteLinks.base}/api/feedback'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'category': _category, 'message': text, 'accessToken': token}),
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (res.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you! Your feedback was sent.')),
        );
        Navigator.of(context).pop();
      } else if (res.statusCode == 429) {
        _snack('You\'ve sent several already — please try again in an hour.');
      } else if (res.statusCode == 401) {
        _snack('Please sign out and back in, then try again.');
      } else {
        _snack('Couldn\'t send it right now. Please try again.');
      }
    } catch (_) {
      if (mounted) _snack('Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const Text(
            'Tell us what you liked, what confused you, or what broke. '
            'Every message is read by our team.',
            style: TextStyle(color: AppColors.stoneGrey, height: 1.5),
          ),
          const SizedBox(height: 16),
          const Text('What is it about?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _categories.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _category == entry.key,
                  onSelected: _sending ? null : (_) => setState(() => _category = entry.key),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _message,
            enabled: !_sending,
            minLines: 5,
            maxLines: 10,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'e.g. The booking form was easy, but I couldn\'t find…',
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Send feedback'),
          ),
        ],
      ),
    );
  }
}
