import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/faq_content.dart';
import '../providers/chat_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/editorial.dart';
import '../widgets/ui/surfaces.dart';

/// Ask DOTi — a patient-facing help assistant. It answers frequently asked
/// questions about TB treatment from a curated, offline knowledge base. The
/// chat is powered by [ChatProvider.ask], a seam that an AI backend can replace
/// later without changing this screen.
class ChatbotPage extends StatelessWidget {
  final ValueChanged<String>? onViewChange;

  const ChatbotPage({super.key, this.onViewChange});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ChatProvider(),
      child: const _ChatView(),
    );
  }
}

/// A line icon for each FAQ category, for the question cards.
IconData _categoryIcon(String category) => switch (category) {
  'Your Medicines' => Icons.medication_outlined,
  'Side Effects' => Icons.healing_outlined,
  'Missed Doses' => Icons.event_busy_outlined,
  'Recording Your Dose' => Icons.videocam_outlined,
  'Reminders & Alarm' => Icons.alarm_outlined,
  'Follow-up Visits' => Icons.event_available_outlined,
  _ => Icons.help_outline_rounded,
};

class _ChatView extends StatefulWidget {
  const _ChatView();

  @override
  State<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<_ChatView> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    _input.clear();
    FocusScope.of(context).unfocus();
    await context.read<ChatProvider>().send(text);
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final chat = context.watch<ChatProvider>();

    return LayoutBuilder(
      builder: (context, c) {
        final side = sideGutter(context, width: c.maxWidth);
        return Column(
          children: [
            _header(p, side, chat.hasConversation),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.medium),
                child: chat.hasConversation
                    ? KeyedSubtree(
                        key: const ValueKey('chat'),
                        child: _transcript(p, chat, side),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('empty'),
                        child: _emptyState(p, side),
                      ),
              ),
            ),
            _inputBar(p, side),
          ],
        );
      },
    );
  }

  Widget _header(AppPalette p, double side, bool hasConversation) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        MediaQuery.paddingOf(context).top + 12,
        side,
        12,
      ),
      child: PageHeader(
        light: 'Ask',
        bold: 'DOTi',
        icon: Icons.forum_rounded,
        subtitle: 'Answers about your TB treatment',
        leading: const _DotiAvatar(size: 44),
        actions: [
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: hasConversation
                ? CircleIconButton(
                    key: const ValueKey('clear'),
                    icon: Icons.refresh_rounded,
                    tooltip: 'Clear chat',
                    onPressed: () => context.read<ChatProvider>().reset(),
                  )
                : const SizedBox(key: ValueKey('none'), width: 44, height: 44),
          ),
        ],
      ),
    );
  }

  // Empty state: a short intro + the most common questions to tap.
  Widget _emptyState(AppPalette p, double side) {
    final popular = kFaqEntries.take(6).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(side, 4, side, 16),
      children: [
        FadeSlideIn(
          index: 1,
          child: GlassCard(
            radius: AppRadius.card,
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconCircle(
                  icon: Icons.waving_hand_rounded,
                  size: 40,
                  background: p.primarySoft,
                  color: p.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hi! I’m DOTi',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ask me about your medicines, reminders, side effects, or how to '
                        'record your dose. Tap a question to start.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: p.textBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        const FadeSlideIn(index: 2, child: Eyebrow('POPULAR QUESTIONS')),
        const SizedBox(height: 10),
        // Two-column grid of question cards; rows keep equal heights.
        for (var r = 0; r < popular.length; r += 2)
          FadeSlideIn(
            index: 3 + r ~/ 2,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _questionCard(p, popular[r])),
                    const SizedBox(width: 10),
                    Expanded(
                      child: r + 1 < popular.length
                          ? _questionCard(p, popular[r + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _questionCard(AppPalette p, FaqEntry entry) {
    return PressableScale(
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => _send(entry.question),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: p.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconCircle(icon: _categoryIcon(entry.category), size: 36),
                const SizedBox(height: 10),
                Text(
                  entry.question,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transcript(AppPalette p, ChatProvider chat, double side) {
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(side, 4, side, 16),
      itemCount: chat.turns.length,
      itemBuilder: (context, i) {
        final turn = chat.turns[i];
        // Each new message slides in from its own side.
        return FadeSlideIn(
          key: ValueKey(i),
          offset: 10,
          child: turn.fromUser
              ? _userBubble(p, turn.text)
              : _botBubble(p, turn),
        );
      },
    );
  }

  Widget _userBubble(AppPalette p, String text) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [p.primary, p.brandAction],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(22),
            topRight: Radius.circular(22),
            bottomLeft: Radius.circular(22),
            bottomRight: Radius.circular(6),
          ),
          boxShadow: [
            BoxShadow(
              color: p.primary.withValues(alpha: 0.25),
              blurRadius: 14,
              spreadRadius: -6,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            height: 1.35,
          ),
        ),
      ),
    );
  }

  Widget _botBubble(AppPalette p, ChatTurn turn) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14, right: 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _DotiAvatar(size: 30),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(6),
                        topRight: Radius.circular(22),
                        bottomLeft: Radius.circular(22),
                        bottomRight: Radius.circular(22),
                      ),
                      border: Border.all(color: p.borderLight),
                      boxShadow: p.cardShadow,
                    ),
                    child: Text(
                      turn.text,
                      style: TextStyle(
                        color: p.textBody,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ),
                  if (turn.answer != null &&
                      turn.answer!.related.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: turn.answer!.related
                          .map(
                            (e) => ActionChip(
                              label: Text(
                                e.question,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: p.primaryStrong,
                                ),
                              ),
                              onPressed: () => _send(e.question),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Floating pill input. It sits above the floating nav bar (the shell adds
  /// the bar's height to the bottom padding) and the nav hides while typing.
  Widget _inputBar(AppPalette p, double side) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side - 4,
        6,
        side - 4,
        MediaQuery.paddingOf(context).bottom + 10,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: p.borderLight),
          boxShadow: p.floatingShadow,
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Ask a question…',
                  filled: true,
                  fillColor: p.subtle,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: p.primary, width: 1.4),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            CircleIconButton(
              icon: Icons.send_rounded,
              tooltip: 'Send',
              tone: CircleTone.primary,
              size: 48,
              onPressed: () => _send(),
            ),
          ],
        ),
      ),
    );
  }
}

/// DOTi's little avatar: a glossy green orb with a chat glyph.
class _DotiAvatar extends StatelessWidget {
  final double size;

  const _DotiAvatar({required this.size});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.4, -0.5),
          colors: [p.primaryTint, p.primary, p.brandAction],
          stops: const [0, 0.55, 1],
        ),
        boxShadow: p.cardShadow,
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        color: Colors.white,
        size: size * 0.46,
      ),
    );
  }
}
