class _CardShell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String badge;
  final List<Widget> children;
  final VoidCallback onTap;
  final bool autofocus;
  final String snowId;

  const _CardShell({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.badge,
    required this.children,
    required this.onTap,
    required this.snowId,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onTap: onTap,
      autofocus: autofocus,
      scale: 1.02,
      radius: TvSpace.cardRadius,
      onFocusGained: () => SnowService.instance.shake(snowId),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 380,
            height: 250,
            padding: const EdgeInsets.all(20),
            decoration: TvDecor.card(radius: TvSpace.cardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor, size: 26),
                    const SizedBox(width: 10),
                    Text(title, style: TvText.cardTitle),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: TvColors.cardHi, borderRadius: BorderRadius.circular(20)),
                      child: Text(badge, style: TvText.caption),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
                ),
              ],
            ),
          ),
          SnowPile(id: snowId, radius: TvSpace.cardRadius),
        ],
      ),
    );
  }
}
