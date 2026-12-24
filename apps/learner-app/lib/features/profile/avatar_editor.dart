import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:platform_client/platform_client.dart';

class AvatarEditor extends StatefulWidget {
  const AvatarEditor({required this.session, required this.id, super.key});

  final SessionController session;
  final String? id;

  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  final _picker = ImagePicker();
  late Future<Uint8List>? _image = _getImage();
  bool _working = false;
  String? _error;

  Future<Uint8List>? _getImage() {
    final id = widget.id;
    return id == null ? null : widget.session.api.image(id);
  }

  @override
  void didUpdateWidget(covariant AvatarEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) _image = _getImage();
  }

  Future<void> _change() async {
    await _run(() async {
      final image = await _picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;
      if (!RegExp(
        r'\.(png|jpe?g)$',
        caseSensitive: false,
      ).hasMatch(image.name)) {
        throw ClientFailure('Chọn ảnh PNG hoặc JPEG.');
      }
      if (await image.length() > 10 * 1024 * 1024) {
        throw ClientFailure('Ảnh tối đa 10 MB.');
      }
      final media = await widget.session.api.uploadAvatar(
        await image.readAsBytes(),
        image.name,
      );
      final id = media['id'] as String;
      try {
        widget.session.updateProfile(
          await widget.session.api.put('/api/v1/me/avatar', {'mediaId': id}),
        );
      } catch (_) {
        // If the server already linked the image, it rejects this cleanup.
        try {
          await widget.session.api.delete('/api/v1/media/$id');
        } catch (_) {}
        rethrow;
      }
    });
  }

  Future<void> _remove() async {
    final id = widget.id;
    if (id == null) return;
    await _run(() async {
      widget.session.updateProfile(
        await widget.session.api.put('/api/v1/me/avatar', {'mediaId': null}),
      );
      await widget.session.api.delete('/api/v1/media/$id');
    });
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) setState(() => _error = ClientFailure.messageFor(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          FutureBuilder<Uint8List>(
            future: _image,
            builder: (context, snapshot) => CircleAvatar(
              radius: 32,
              backgroundImage: snapshot.data == null
                  ? null
                  : MemoryImage(snapshot.data!),
              child: snapshot.data == null
                  ? Icon(
                      snapshot.hasError
                          ? Icons.broken_image_outlined
                          : Icons.person_outline,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Wrap(
              spacing: 5,
              children: [
                TextButton.icon(
                  onPressed: _working ? null : _change,
                  label: Text(_working ? 'Đang xử lý…' : 'Chọn ảnh đại diện'),
                  icon: const Icon(Icons.image_outlined),
                ),
                if (widget.id != null)
                  TextButton(
                    onPressed: _working ? null : _remove,
                    child: const Text('Gỡ và xóa ảnh'),
                  ),
              ],
            ),
          ),
        ],
      ),
      if (_error != null)
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
