import 'package:flutter/material.dart';

/// Avatar do usuário: foto (só URL https) ou a inicial do nome.
/// Se a imagem falhar ao carregar, mostra a inicial em vez de quebrar.
class UserAvatar extends StatefulWidget {
  const UserAvatar({
    super.key,
    required this.name,
    required this.avatarUrl,
    this.radius,
    this.fontSize,
  });

  final String name;
  final String avatarUrl;
  final double? radius;
  final double? fontSize;

  /// Só aceita endereços https válidos.
  static bool isValidUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  bool _failed = false;

  @override
  void didUpdateWidget(UserAvatar old) {
    super.didUpdateWidget(old);
    if (old.avatarUrl != widget.avatarUrl) _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showImage = !_failed && UserAvatar.isValidUrl(widget.avatarUrl);
    final initial =
        widget.name.trim().isNotEmpty ? widget.name.trim()[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: scheme.secondaryContainer,
      foregroundColor: scheme.onSecondaryContainer,
      backgroundImage: showImage ? NetworkImage(widget.avatarUrl.trim()) : null,
      onBackgroundImageError: showImage
          ? (_, __) {
              if (mounted) setState(() => _failed = true);
            }
          : null,
      child: showImage
          ? null
          : Text(initial, style: TextStyle(fontSize: widget.fontSize)),
    );
  }
}
