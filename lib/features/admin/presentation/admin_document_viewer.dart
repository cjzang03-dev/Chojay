import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../../../core/theme/app_theme.dart';
import '../data/admin_repository.dart';

/// Shows ID documents inside the app: photos with pinch-to-zoom, PDFs page by
/// page. The files stay in memory and are gone when the screen closes.
class AdminDocumentViewer extends StatelessWidget {
  const AdminDocumentViewer({
    super.key,
    required this.title,
    required this.files,
  });

  final String title;
  final List<IdDocumentFile> files;

  @override
  Widget build(BuildContext context) {
    final body = files.length == 1
        ? _DocumentView(file: files.first)
        : TabBarView(children: [for (final f in files) _DocumentView(file: f)]);
    final scaffold = Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // The app-wide button style is a white circle; on black that hid the arrow.
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: files.length == 1
            ? null
            : TabBar(
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                indicatorColor: AppColors.saffron,
                tabs: [for (final f in files) Tab(text: f.label)],
              ),
      ),
      body: body,
    );
    return files.length == 1
        ? scaffold
        : DefaultTabController(length: files.length, child: scaffold);
  }
}

class _DocumentView extends StatelessWidget {
  const _DocumentView({required this.file});
  final IdDocumentFile file;

  @override
  Widget build(BuildContext context) {
    if (file.isPdf) return _PdfView(file: file);
    return Column(
      children: [
        Expanded(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 6,
            child: Center(
              child: Image.memory(
                file.bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const _CantShow(),
              ),
            ),
          ),
        ),
        const _Hint('Pinch to zoom'),
      ],
    );
  }
}

class _PdfView extends StatefulWidget {
  const _PdfView({required this.file});
  final IdDocumentFile file;

  @override
  State<_PdfView> createState() => _PdfViewState();
}

class _PdfViewState extends State<_PdfView> {
  late final PdfControllerPinch _controller = PdfControllerPinch(
    document: PdfDocument.openData(widget.file.bytes),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: PdfViewPinch(
            controller: _controller,
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
              options: const DefaultBuilderOptions(),
              documentLoaderBuilder: (_) => const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
              pageLoaderBuilder: (_) => const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
              errorBuilder: (_, _) => const _CantShow(),
            ),
          ),
        ),
        const _Hint('PDF · scroll for more pages, pinch to zoom'),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white60, fontSize: 12),
      ),
    ),
  );
}

class _CantShow extends StatelessWidget {
  const _CantShow();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Text(
        "This file couldn't be shown. Ask them to upload it again as a photo (JPG or PNG) or PDF.",
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white70),
      ),
    ),
  );
}
