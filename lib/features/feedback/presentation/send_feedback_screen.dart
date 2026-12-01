import 'package:flutter/material.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_theme.dart';

/// Sends feedback to the team through the `submit_feedback` database
/// function (sign-in check, topic list, length and rate limits; see
/// RUN_THIS_4_app_feedback.sql). It shows up on the website's admin
/// Feedback page.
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
    setState(() => _sending = true);
    try {
      await supabase
          .rpc('submit_feedback', params: {'p_category': _category, 'p_message': text})
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you! Your feedback was sent.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _snack('Couldn\'t send it. ${friendlyError(e)}');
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
