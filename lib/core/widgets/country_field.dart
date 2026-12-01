import 'package:flutter/material.dart';

import '../data/countries.dart';

/// A text box for passport nationality: suggestions appear as you type, and
/// any country typed in full is accepted even if it isn't in the list.
class CountryField extends StatelessWidget {
  const CountryField({
    super.key,
    required this.onChanged,
    this.initialValue,
    this.enabled = true,
  });

  final ValueChanged<String?> onChanged;
  final String? initialValue;
  final bool enabled;

  static String? _match(String text) {
    final typed = text.trim().toLowerCase();
    if (typed.isEmpty) return null;
    for (final c in countries) {
      if (c.toLowerCase() == typed) return c;
    }
    return text.trim();
  }

  @override
  Widget build(BuildContext context) {
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: initialValue ?? ''),
      optionsBuilder: (value) {
        final typed = value.text.trim().toLowerCase();
        if (typed.isEmpty) return const Iterable<String>.empty();
        final starts = countries.where((c) => c.toLowerCase().startsWith(typed));
        final contains = countries.where(
            (c) => !c.toLowerCase().startsWith(typed) && c.toLowerCase().contains(typed));
        return [...starts, ...contains].take(8);
      },
      onSelected: onChanged,
      fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
        return TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.countryName],
          decoration: const InputDecoration(
            hintText: 'Type your country',
            prefixIcon: Icon(Icons.public_rounded),
          ),
          onChanged: (text) => onChanged(_match(text)),
          onSubmitted: (_) => onSubmitted(),
        );
      },
    );
  }
}
