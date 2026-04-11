import 'package:flutter/material.dart';
import '../core/api/app_colors.dart';

class QuickActionsGrid extends StatefulWidget {
  final List<QuickActionItem> actions;

  const QuickActionsGrid({
    Key? key,
    required this.actions,
  }) : super(key: key);

  @override
  State<QuickActionsGrid> createState() => _QuickActionsGridState();
}

class _QuickActionsGridState extends State<QuickActionsGrid> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Group actions into pages of 4 (2x2 grid)
    final List<List<QuickActionItem>> pages = [];
    for (var i = 0; i < widget.actions.length; i += 4) {
      final end =
          (i + 4 < widget.actions.length) ? i + 4 : widget.actions.length;
      pages.add(widget.actions.sublist(i, end));
    }

    return Column(
      children: [
        // Grid carousel
        SizedBox(
          height: 200,
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (index) {
              setState(() => _currentPage = index);
            },
            itemCount: pages.length,
            itemBuilder: (context, pageIndex) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildGrid(pages[pageIndex]),
              );
            },
          ),
        ),

        // Page indicators
        if (pages.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              pages.length,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: _currentPage == index ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _currentPage == index
                      ? AppColors.primary
                      : AppColors.primary.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGrid(List<QuickActionItem> items) {
    // Fill remaining slots with empty containers to maintain 2x2 layout
    while (items.length < 4) {
      items = [...items, QuickActionItem.empty()];
    }

    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(child: _QuickActionCard(item: items[0])),
              const SizedBox(width: 12),
              Expanded(child: _QuickActionCard(item: items[1])),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            children: [
              Expanded(child: _QuickActionCard(item: items[2])),
              const SizedBox(width: 12),
              Expanded(child: _QuickActionCard(item: items[3])),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final QuickActionItem item;

  const _QuickActionCard({required this.item});

  @override
  Widget build(BuildContext context) {
    if (item.isEmpty) {
      return const SizedBox.shrink();
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: item.color.withOpacity(0.15),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: item.color.withOpacity(0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: item.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  item.icon,
                  color: item.color,
                  size: 26,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.darkGrey,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class QuickActionItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool isEmpty;

  const QuickActionItem({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.isEmpty = false,
  });

  factory QuickActionItem.empty() => const QuickActionItem(
        icon: Icons.circle,
        label: '',
        color: Colors.transparent,
        isEmpty: true,
      );
}
