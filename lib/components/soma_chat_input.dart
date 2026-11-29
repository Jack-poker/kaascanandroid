import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/services/soma_usage.dart';
import 'package:kaascan/provider/values_provider.dart';

/// The two Soma engines a parent can pick. Values match the backend's
/// `engine` field on POST /ask.
enum SomaEngine { big, nano }

extension SomaEngineInfo on SomaEngine {
  String get label => this == SomaEngine.big ? 'Big Soma' : 'Nano Soma';
  String get blurb => this == SomaEngine.big
      ? 'Smartest. Reads files and photos, handles long questions.'
      : 'Fastest. Quick answers for simple questions, no files.';
  SomaRobotColor get robotColor =>
      this == SomaEngine.big ? SomaRobotColor.purple : SomaRobotColor.green;
}

/// The engine's own Soma robot: purple for Big, green for Nano.
class _EngineRobot extends StatelessWidget {
  const _EngineRobot(this.engine, {required this.size});

  final SomaEngine engine;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The robot fills under half of its animation canvas.
    final canvas = size * 2.3;
    return IgnorePointer(
      child: SizedBox(
        width: size,
        height: size,
        child: OverflowBox(
          maxWidth: canvas,
          maxHeight: canvas,
          child: SomaRobot(
            size: canvas,
            floating: false,
            color: engine.robotColor,
          ),
        ),
      ),
    );
  }
}

const _ink = Color(0xFF11142D);

// The chat box wears the "Chat box & menu" colour from Personalise Soma;
// these follow it so text and buttons stay readable on light or dark.
bool get _darkBox => somaInputSurface.computeLuminance() < 0.3;
Color get _boxInk => somaInkOn(somaInputSurface);
Color get _tone => _darkBox ? Colors.white : somaAppColor;
const _maxAttachments = 3;
const _maxBytes = 5 * 1024 * 1024;

/// Camera, Photos and Files in the "+" menu. Off until the backend's
/// attachment reading is ready; they show as "Soon" meanwhile.
const _attachmentsEnabled = false;

/// Soma Report (scan a report card) in the "+" menu.
const _somaReportEnabled = true;

class SomaChatInput extends StatelessWidget {
  const SomaChatInput({
    super.key,
    required this.controller,
    required this.attachments,
    required this.onAttach,
    required this.onRemoveAttachment,
    required this.engine,
    required this.onEngineChanged,
    required this.waiting,
    required this.onSend,
    required this.onScan,
    this.onChanged,
    this.showAdd = true,
    this.hintText,
  })  : showTools = true,
        maxLength = null,
        enabled = true;

  /// The same chat box without the "+" menu and the model picker: one line
  /// and the send button (used by the Soma report team).
  const SomaChatInput.simple({
    super.key,
    required this.controller,
    required this.onSend,
    this.waiting = false,
    this.enabled = true,
    this.hintText,
    this.maxLength,
  })  : showTools = false,
        attachments = const [],
        onAttach = _ignore,
        onRemoveAttachment = _ignore,
        engine = SomaEngine.big,
        onEngineChanged = _ignore,
        onScan = _nothing,
        onChanged = null,
        showAdd = false;

  static void _ignore(Object? _) {}
  static void _nothing() {}

  final bool showTools;
  /// The "+" button (Soma Report, files). Off where it doesn't apply.
  final bool showAdd;
  final String? hintText;
  final int? maxLength;
  final bool enabled;

  final TextEditingController controller;
  final List<ChatAttachment> attachments;
  final ValueChanged<ChatAttachment> onAttach;
  final ValueChanged<int> onRemoveAttachment;
  final SomaEngine engine;
  final ValueChanged<SomaEngine> onEngineChanged;
  final bool waiting;
  final VoidCallback onSend;
  final VoidCallback onScan;
  final ValueChanged<String>? onChanged;

  bool get _canSend =>
      enabled &&
      !waiting &&
      (controller.text.trim().isNotEmpty || attachments.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The simple box has no parent rebuilding it as the parent types.
      listenable: Listenable.merge([SomaRobotTheme.all, controller]),
      builder: (context, _) => _box(context),
    );
  }

  Widget _box(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: somaInputSurface,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attachments.isNotEmpty) ...[
            _AttachmentStrip(
              attachments: attachments,
              onRemove: onRemoveAttachment,
            ),
            if (engine == SomaEngine.nano)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Nano Soma can\'t read files. Switch to Big Soma to use them.',
                  style: GoogleFonts.outfit(
                    color: const Color(0xFFB45309),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            const SizedBox(height: 6),
          ],
          if (!showTools)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _field()),
                const SizedBox(width: 8),
                _SendButton(enabled: _canSend, waiting: waiting, onTap: onSend),
              ],
            )
          else ...[
          _field(),
          const SizedBox(height: 8),
          Row(
            children: [
              if (showAdd) ...[
                _RoundButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Add files or photos',
                  onTap: () => _openAddMenu(context),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(child: _EngineMenu(engine: engine, onChanged: onEngineChanged)),
              // Today's AI allowance, beside Big Soma (Nano is free). It
              // shrinks first on small screens.
              if (engine == SomaEngine.big) ...[
                const SizedBox(width: 6),
                Flexible(child: _TokenMeter(waiting: waiting)),
              ],
              const Spacer(),
              _SendButton(
                enabled: _canSend,
                waiting: waiting,
                onTap: onSend,
              ),
            ],
          ),
          ],
        ],
      ),
    );
  }

  Widget _field() => TextField(
        controller: controller,
        enabled: enabled,
        minLines: 1,
        maxLines: showTools ? 5 : 4,
        maxLength: maxLength,
        cursorColor: _tone,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: showTools ? null : TextInputAction.send,
        onSubmitted: showTools ? null : (_) => _canSend ? onSend() : null,
        onChanged: onChanged,
        style: GoogleFonts.outfit(color: _boxInk, fontSize: 16),
        decoration: InputDecoration(
          isDense: true,
          hintText: hintText ?? 'Ask me anything about your kids…',
          hintStyle: GoogleFonts.outfit(
            color: _boxInk.withValues(alpha: 0.45),
            fontSize: 16,
          ),
          counterText: '',
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: showTools ? 8 : 11),
        ),
      );

  // ── adding files ──────────────────────────────────────────────────────────

  void _openAddMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: somaInputSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) {
        Widget badge(String text, Color color) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                text,
                style: GoogleFonts.outfit(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            );

        // Not available yet: shown greyed out so parents know it's coming.
        Widget soon(IconData icon, String label, String sub, VoidCallback go) {
          if (_attachmentsEnabled) {
            return ListTile(
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _tone.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _tone),
              ),
              title: Text(label,
                  style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w600, color: _boxInk)),
              subtitle: Text(sub,
                  style: GoogleFonts.outfit(
                      fontSize: 12, color: _boxInk.withValues(alpha: 0.55))),
              onTap: () {
                Navigator.pop(sheet);
                go();
              },
            );
          }
          return Opacity(
            opacity: 0.45,
            child: ListTile(
              enabled: false,
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _boxInk.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _boxInk.withValues(alpha: 0.6)),
              ),
              title: Row(
                children: [
                  Text(label,
                      style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w600, color: _boxInk)),
                  const SizedBox(width: 8),
                  badge('SOON', _boxInk),
                ],
              ),
              subtitle: Text(sub,
                  style: GoogleFonts.outfit(
                      fontSize: 12, color: _boxInk.withValues(alpha: 0.55))),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: _somaReportEnabled ? 1 : 0.45,
                  child: ListTile(
                    enabled: _somaReportEnabled,
                    leading: Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _tone.withValues(alpha: _darkBox ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const _EngineRobot(SomaEngine.big, size: 34),
                    ),
                    title: Row(
                      children: [
                        Text('Soma Report',
                            style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w600, color: _boxInk)),
                        const SizedBox(width: 8),
                        _somaReportEnabled
                            ? badge('BETA', _tone)
                            : badge('SOON', _boxInk),
                      ],
                    ),
                    subtitle: Text('Scan a school report card',
                        style: GoogleFonts.outfit(
                            fontSize: 12, color: _boxInk.withValues(alpha: 0.55))),
                    onTap: () {
                      Navigator.pop(sheet);
                      onScan();
                    },
                  ),
                ),
                Divider(height: 16, indent: 20, endIndent: 20, color: _boxInk.withValues(alpha: 0.1)),
                soon(Icons.photo_camera_rounded, 'Camera',
                    'Take a photo of a receipt or report',
                    () => _pickImage(ImageSource.camera)),
                soon(Icons.photo_library_rounded, 'Photos',
                    'Choose an image from your gallery',
                    () => _pickImage(ImageSource.gallery)),
                soon(Icons.attach_file_rounded, 'Files',
                    'PDF, text or CSV, up to 5 MB', _pickFile),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _hasRoom() {
    if (attachments.length < _maxAttachments) return true;
    Fluttertoast.showToast(msg: 'You can attach up to $_maxAttachments files');
    return false;
  }

  void _accept(String name, String mime, Uint8List bytes) {
    if (bytes.length > _maxBytes) {
      Fluttertoast.showToast(msg: '$name is larger than 5 MB');
      return;
    }
    onAttach(ChatAttachment(name: name, mime: mime, bytes: bytes));
  }

  Future<void> _pickImage(ImageSource source) async {
    if (!_hasRoom()) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 75,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      _accept(file.name, _mimeFor(file.name, file.mimeType), bytes);
    } catch (e) {
      Fluttertoast.showToast(msg: 'Could not open the photo');
    }
  }

  Future<void> _pickFile() async {
    if (!_hasRoom()) return;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'txt', 'csv', 'jpg', 'jpeg', 'png', 'webp'],
        withData: true,
      );
      final file = result?.files.single;
      final bytes = file?.bytes;
      if (file == null || bytes == null) return;
      _accept(file.name, _mimeFor(file.name, null), bytes);
    } catch (e) {
      Fluttertoast.showToast(msg: 'Could not open the file');
    }
  }

  static String _mimeFor(String name, String? reported) {
    if (reported != null && reported.isNotEmpty) return reported;
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'jpg' || 'jpeg' => 'image/jpeg',
      'pdf' => 'application/pdf',
      'csv' => 'text/csv',
      _ => 'text/plain',
    };
  }
}

// ── pieces ──────────────────────────────────────────────────────────────────

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _tone.withValues(alpha: _darkBox ? 0.14 : 0.08),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: _tone, size: 24),
          ),
        ),
      ),
    );
  }
}

/// The model picker: a compact pill that opens a dropdown card anchored to it.
class _EngineMenu extends StatefulWidget {
  const _EngineMenu({required this.engine, required this.onChanged});

  final SomaEngine engine;
  final ValueChanged<SomaEngine> onChanged;

  @override
  State<_EngineMenu> createState() => _EngineMenuState();
}

class _EngineMenuState extends State<_EngineMenu> {
  final _controller = MenuController();
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 8),
      onOpen: () => setState(() => _open = true),
      onClose: () => setState(() => _open = false),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(somaInputSurface),
        surfaceTintColor: WidgetStatePropertyAll(somaInputSurface),
        elevation: const WidgetStatePropertyAll(10),
        shadowColor:
            WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.18)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Text(
            'MODEL',
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
              color: _boxInk.withValues(alpha: 0.45),
            ),
          ),
        ),
        for (final e in SomaEngine.values)
          _EngineOption(
            engine: e,
            selected: e == widget.engine,
            onTap: () {
              _controller.close();
              if (e != widget.engine) widget.onChanged(e);
            },
          ),
      ],
      builder: (context, controller, _) => Semantics(
        button: true,
        label: 'Model: ${widget.engine.label}',
        child: Material(
          color: _open
              ? _tone.withValues(alpha: _darkBox ? 0.2 : 0.12)
              : _tone.withValues(alpha: _darkBox ? 0.12 : 0.06),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => controller.isOpen ? controller.close() : controller.open(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 8, 7, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _EngineRobot(widget.engine, size: 20),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.engine.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: _boxInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: _boxInk.withValues(alpha: 0.5),
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EngineOption extends StatelessWidget {
  const _EngineOption({
    required this.engine,
    required this.selected,
    required this.onTap,
  });

  final SomaEngine engine;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tag = engine == SomaEngine.big ? 'Smart' : 'Fast';
    return Semantics(
      button: true,
      selected: selected,
      label: '${engine.label}. ${engine.blurb}',
      child: Material(
        color: selected ? _tone.withValues(alpha: 0.06) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 280,
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: engine.robotColor.inner
                        .withValues(alpha: selected ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? engine.robotColor.inner
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _EngineRobot(engine, size: 32),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              engine.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _boxInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: _boxInk.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tag,
                              style: GoogleFonts.outfit(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: _boxInk.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        engine.blurb,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          height: 1.3,
                          color: _boxInk.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(Icons.check_rounded,
                      color: _tone, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.waiting,
    required this.onTap,
  });

  final bool enabled;
  final bool waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Send',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: enabled || waiting ? _tone : _boxInk.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Center(
              child: waiting
                  ? const _ThinkingDots()
                  : SomaSendIcon(
                      color: _darkBox && (enabled || waiting)
                          ? _ink
                          : Colors.white,
                      size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three dots that brighten one after another: Soma is thinking.
class _ThinkingDots extends StatefulWidget {
  const _ThinkingDots();

  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Soma is thinking',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              _dot(i),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dot(int i) {
    // Each dot peaks a third of a cycle after the one before it.
    final phase = (_c.value - i / 3) % 1.0;
    final wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
    final t = Curves.easeInOut.transform(wave);
    return Transform.translate(
      offset: Offset(0, -2.5 * t),
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: (_darkBox ? _ink : Colors.white)
              .withValues(alpha: 0.3 + 0.7 * t),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _AttachmentStrip extends StatelessWidget {
  const _AttachmentStrip({required this.attachments, required this.onRemove});

  final List<ChatAttachment> attachments;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final a = attachments[i];
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 6),
                child: AttachmentPreview(attachment: a, size: 56),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: GestureDetector(
                  onTap: () => onRemove(i),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _boxInk,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.close_rounded,
                        color: Colors.white, size: 13),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A square thumbnail for a photo, or a file tile with its type and name.
class AttachmentPreview extends StatelessWidget {
  const AttachmentPreview({
    super.key,
    required this.attachment,
    this.size = 56,
  });

  final ChatAttachment attachment;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (attachment.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          attachment.bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    final ext = attachment.name.contains('.')
        ? attachment.name.split('.').last.toUpperCase()
        : 'FILE';
    return Container(
      width: size * 2.4,
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _tone.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            ext == 'PDF'
                ? Icons.picture_as_pdf_rounded
                : Icons.description_rounded,
            color: _tone,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _boxInk),
                ),
                Text(
                  ext,
                  style: GoogleFonts.outfit(
                      fontSize: 11, color: _boxInk.withValues(alpha: 0.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── token meter ─────────────────────────────────────────────────────────────

/// A small ring that fills as the parent uses today's AI allowance. Tap for
/// the details. Hidden when the panel sets no limit.
class _TokenMeter extends StatefulWidget {
  const _TokenMeter({required this.waiting});
  final bool waiting;

  @override
  State<_TokenMeter> createState() => _TokenMeterState();
}

class _TokenMeterState extends State<_TokenMeter> {
  @override
  void initState() {
    super.initState();
    SomaUsage.refresh();
  }

  @override
  void didUpdateWidget(_TokenMeter old) {
    super.didUpdateWidget(old);
    // An answer just arrived: it may have used tokens.
    if (old.waiting && !widget.waiting) SomaUsage.refresh();
  }

  static Color toneFor(SomaUsage u) => u.over
      ? const Color(0xFFE5484D)
      : u.percent >= 80
          ? const Color(0xFFF5A524)
          : _tone;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SomaUsage?>(
      valueListenable: SomaUsage.current,
      builder: (context, u, _) {
        // Always shown beside Big Soma: the ring fills toward today's limit.
        final limited = u != null && u.limited;
        final color = u == null ? _boxInk.withValues(alpha: 0.35) : toneFor(u);
        final label = u == null
            ? '—'
            : limited
                ? '${compactTokens(u.used)}/${compactTokens(u.limit)}'
                : compactTokens(u.used);
        return Semantics(
          button: true,
          label: u == null
              ? 'AI usage'
              : limited
                  ? 'AI used today: ${u.percent.round()} percent of the daily limit'
                  : 'AI used today: ${u.used} tokens, no daily limit',
          child: Material(
            color: _tone.withValues(alpha: _darkBox ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _showUsage(context, u),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(7, 7, 10, 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: limited ? (u.percent / 100).clamp(0.0, 1.0) : 0.0),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, __) => SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: v,
                                strokeWidth: 3,
                                strokeCap: StrokeCap.round,
                                backgroundColor: _boxInk.withValues(alpha: 0.12),
                                color: color,
                              ),
                            ),
                          ),
                          if (u != null && !limited) Icon(Icons.all_inclusive_rounded, size: 11, color: _boxInk.withValues(alpha: 0.55)),
                          if (u != null && u.over) Icon(Icons.bolt_rounded, size: 11, color: color),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _boxInk.withValues(alpha: 0.75),
                            fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showUsage(BuildContext context, SomaUsage? u) {
    SomaUsage.refresh();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: somaInputSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _UsageSheet(usage: u),
    );
  }
}

class _UsageSheet extends StatelessWidget {
  const _UsageSheet({required this.usage});
  final SomaUsage? usage;

  String _resetsIn() {
    final at = usage?.resetsAt;
    if (at == null) return 'soon';
    final d = at.difference(DateTime.now());
    if (d.isNegative) return 'soon';
    final h = d.inHours, m = d.inMinutes % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  Widget _plain(String title, String body) => SafeArea(
        child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(width: 40, height: 4, decoration: BoxDecoration(color: _boxInk.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 18),
              Row(children: [
                const _EngineRobot(SomaEngine.big, size: 30),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w600, color: _boxInk))),
              ]),
              const SizedBox(height: 10),
              Text(body, style: GoogleFonts.outfit(fontSize: 14, height: 1.4, color: _boxInk.withValues(alpha: 0.7))),
            ],
          ),
        ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final usage = this.usage;
    if (usage == null) {
      return _plain('AI usage', 'Your daily AI usage will show here once Somakadi turns it on. Nano Soma is always free.');
    }
    if (!usage.limited) {
      return _plain('${compactTokens(usage.used)} tokens today',
          'There is no daily limit right now. When Somakadi sets one, this ring fills as you use Big Soma. Nano Soma is always free.');
    }
    final u = usage;
    final color = _TokenMeterState.toneFor(u);
    final muted = _boxInk.withValues(alpha: 0.55);
    return SafeArea(
      child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 40, height: 4, decoration: BoxDecoration(color: _boxInk.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const _EngineRobot(SomaEngine.big, size: 30),
                const SizedBox(width: 8),
                Text('Big Soma today', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w600, color: _boxInk)),
                const Spacer(),
                Text('${u.percent.round()}%', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w600, color: color)),
              ],
            ),
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: compactTokens(u.used), style: GoogleFonts.outfit(fontSize: 30, fontWeight: FontWeight.w700, color: _boxInk)),
                TextSpan(text: '  of ${compactTokens(u.limit)} tokens', style: GoogleFonts.outfit(fontSize: 15, color: muted)),
              ]),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 8,
                child: Stack(
                  children: [
                    Container(color: _boxInk.withValues(alpha: 0.08)),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: (u.percent / 100).clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => FractionallySizedBox(
                        widthFactor: v,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(colors: [color.withValues(alpha: 0.75), color]),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(u.over ? 'Used up for today' : '${compactTokens(u.remaining)} left',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: u.over ? color : _boxInk)),
                ),
                Icon(Icons.schedule_rounded, size: 14, color: muted),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('Resets in ${_resetsIn()}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.outfit(fontSize: 13, color: muted)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _boxInk.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(14)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _EngineRobot(SomaEngine.nano, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      u.over
                          ? 'Soma is answering with Nano Soma until the reset. Nano is free and always on.'
                          : 'When this runs out, Soma keeps helping with Nano Soma until midnight. Nano is free.',
                      style: GoogleFonts.outfit(fontSize: 13, height: 1.35, color: _boxInk.withValues(alpha: 0.75)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

