import 'package:flutter/material.dart';

/// Stand-in picture for a trip with no photo of its own: a real Bhutan photo
/// (not an icon placeholder) with a small "Sample photo" label, as the website does.
class SamplePhoto extends StatelessWidget {
  const SamplePhoto({super.key, this.labelAlignment = Alignment.bottomLeft});

  final Alignment labelAlignment;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/images/tigers_nest.jpg', fit: BoxFit.cover),
        Align(
          alignment: labelAlignment,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.photo_camera_outlined, size: 12, color: Colors.white),
                  SizedBox(width: 4),
                  Text('Sample photo',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
