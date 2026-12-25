/// The assistant — the same one as the web's floating widget, as a full
/// screen.
///
/// **The conversation's memory is the `context` round trip.** Each answer's
/// context goes back with the next question, which is what lets "what about
/// Pune?" amend the last search instead of starting a new one. Nothing else is
/// remembered, here or on the server, so leaving the screen ends the thread.
///
/// Links inside answers are web paths. They go through
/// [routeForAssistantLink] and become known routes, or nothing — never a URL.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../data/models/assistant.dart';
import '../../../routing/router.dart';
import '../authentication/auth_controller.dart';
import '../jobs/jobs_controller.dart';
import '../settings/settings_parts.dart';

/// `Assistant::MAX_INPUT` — past this is a paste, not a question. The server
/// truncates rather than refusing; capping the field here says so up front.
const assistantMaxInput = 400;

sealed class Turn {
  const Turn();
}

class YouTurn extends Turn {
  const YouTurn(this.text);
  final String text;
}

class BotTurn extends Turn {
  const BotTurn(this.answer);
  final AssistantAnswer answer;
}

class ErrorTurn extends Turn {
  const ErrorTurn(this.text);
  final String text;
}

class AssistantState {
  const AssistantState({
    this.turns = const [],
    this.chips = const [],
    this.busy = false,
    this.context,
  });

  final List<Turn> turns;
  final List<String> chips;
  final bool busy;
  final AssistantContext? context;

  AssistantState copyWith({
    List<Turn>? turns,
    List<String>? chips,
    bool? busy,
    AssistantContext? context,
    bool clearContext = false,
  }) => AssistantState(
    turns: turns ?? this.turns,
    chips: chips ?? this.chips,
    busy: busy ?? this.busy,
    context: clearContext ? null : (context ?? this.context),
  );
}

class AssistantController extends AutoDisposeNotifier<AssistantState> {
  @override
  AssistantState build() {
    _loadStarters();
    return const AssistantState();
  }

  Future<void> _loadStarters() async {
    try {
      final intents = await ref.read(assistantRepositoryProvider).intents();
      if (state.turns.isEmpty) state = state.copyWith(chips: intents.chips);
    } catch (_) {
      // Starters are a convenience; the box still works without them.
    }
  }

  Future<void> ask(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || state.busy) return;

    state = state.copyWith(
      turns: [...state.turns, YouTurn(q)],
      chips: const [],
      busy: true,
    );
    try {
      final out = await ref
          .read(assistantRepositoryProvider)
          .ask(q, context: state.context);
      final a = out.answer;
      final options = a.question?.options ?? const <String>[];
      state = state.copyWith(
        turns: [...state.turns, BotTurn(a)],
        chips: {...options, ...a.chips}.toList(),
        busy: false,
        context: a.context,
        clearContext: a.context == null,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        turns: [...state.turns, ErrorTurn(e.message)],
        busy: false,
      );
    } catch (_) {
      state = state.copyWith(
        turns: [
          ...state.turns,
          const ErrorTurn(
            'I could not reach the server. Check your connection and ask again.',
          ),
        ],
        busy: false,
      );
    }
  }
}

final assistantProvider =
    AutoDisposeNotifierProvider<AssistantController, AssistantState>(
      AssistantController.new,
    );

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    _input.clear();
    ref.read(assistantProvider.notifier).ask(text);
  }

  /// Follow a link from an answer. A jobs search carries its filters into the
  /// Jobs tab first, so the list there is the one the answer counted.
  void _open(String? url) {
    final query = jobQueryForAssistantLink(url);
    if (query != null) ref.read(jobQueryProvider.notifier).state = query;
    final route = routeForAssistantLink(url);
    if (route == null) return;
    // Tabs are switched with go(); the rest stack on top of the assistant so
    // Back returns to the conversation.
    const tabs = {
      Routes.home,
      Routes.jobs,
      Routes.applications,
      Routes.saved,
      Routes.profile,
    };
    tabs.contains(route) ? context.go(route) : context.push(route);
  }


  @override
  Widget build(BuildContext context) {
    final s = ref.watch(assistantProvider);
    final brand = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
    // The first word that is a name rather than an initial, as Home greets:
    // "A Tirumurthy" is Tirumurthy, not "A".
    final words = (ref.watch(currentUserProvider)?.fullName ?? '')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final firstName = words.isEmpty
        ? null
        : words.firstWhere((w) => w.replaceAll('.', '').length > 1, orElse: () => words.first);

    // Keep the newest turn in view.
    ref.listen(assistantProvider.select((s) => s.turns.length), (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    });

    return FloodPage(
      header: PushedHeader(
        title: '$brand AI',
        titleSize: 19,
        leading: const _BotMark(size: 46, glow: true),
        subtitle: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(color: C.ok500, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            const Flexible(child: Text('Your career assistant', style: TextStyle(fontSize: 12))),
          ],
        ),
      ),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        children: [
          _Intro(firstName: (firstName ?? '').isEmpty ? null : firstName),
          const SizedBox(height: 12),
          for (final t in s.turns) ...[
            switch (t) {
              YouTurn(:final text) => _YouBubble(text),
              BotTurn(:final answer) => _BotBubble(
                answer: answer,
                onOpen: _open,
              ),
              ErrorTurn(:final text) => _ErrorBubble(text),
            },
            const SizedBox(height: 12),
          ],
          if (s.busy) const _Typing(),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Wrapped, not a sideways-scrolling row: a suggestion past the
          // right edge is one nobody sees. Measured — the second of two
          // starter chips sat at x=431 on a 390px phone.
          if (s.chips.isNotEmpty && !s.busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final chip in s.chips.take(6)) _Chip(label: chip, onTap: () => _send(chip)),
                  ],
                ),
              ),
            ),
          _InputBar(
            controller: _input,
            busy: s.busy,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

/// The assistant's mark: a sparkle on the mint-to-teal tile.
class _BotMark extends StatelessWidget {
  const _BotMark({this.size = 32, this.glow = false});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .34),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [C.mint, C.teal500],
          ),
          boxShadow: glow
              ? const [BoxShadow(color: Color(0x4D0E9B93), blurRadius: 20, offset: Offset(0, 8))]
              : null,
        ),
        child: Icon(Icons.auto_awesome_rounded, size: size * .5, color: C.night),
      ),
    );
  }
}

/// A bot turn: the mark at the foot of the bubble, as the design draws it.
class _BotRow extends StatelessWidget {
  const _BotRow({required this.child, this.wide = false});
  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final max = MediaQuery.sizeOf(context).width - 32 - 40;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const _BotMark(),
        const SizedBox(width: 8),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? max : (max < 290 ? max : 290)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: const BoxDecoration(
                color: C.surface,
                boxShadow: Fx.softShadow,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  bottomLeft: Radius.circular(6),
                ),
              ),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({this.firstName});
  final String? firstName;

  @override
  Widget build(BuildContext context) {
    final hi = firstName == null ? 'Hi! ' : 'Hi $firstName! ';
    return _BotRow(
      child: Text(
        '${hi}Ask me to find jobs, check how complete your profile is, or see '
        'where your applications stand.',
        style: const TextStyle(fontSize: 13.5, height: 1.5, color: C.ink900),
      ),
    );
  }
}

class _YouBubble extends StatelessWidget {
  const _YouBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [C.brand500, C.violet500],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.45),
          ),
        ),
      ),
    );
  }
}

class _ErrorBubble extends StatelessWidget {
  const _ErrorBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Tag(
          text,
          icon: Icons.error_outline_rounded,
          background: C.bad50,
          foreground: C.bad600,
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: _BotRow(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.more_horiz_rounded, size: 18, color: C.ink500),
            SizedBox(width: 6),
            Text('Thinking…', style: TextStyle(fontSize: 13, color: C.ink500)),
          ],
        ),
      ),
    );
  }
}

class _BotBubble extends StatelessWidget {
  const _BotBubble({required this.answer, required this.onOpen});

  final AssistantAnswer answer;
  final void Function(String? url) onOpen;

  @override
  Widget build(BuildContext context) {
    final a = answer;
    return _BotRow(
      wide: a.items.isNotEmpty || a.facts.isNotEmpty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Rendered as text, never markup: an answer is assembled from job
          // titles and company names other people typed.
          Text(
            a.text,
            style: const TextStyle(fontSize: 13.5, height: 1.5, color: C.ink900),
          ),
          if (a.facts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, f) in a.facts.indexed)
                  _Fact(fact: f, tone: _factTones[i % _factTones.length]),
              ],
            ),
          ],
          if (a.items.isNotEmpty) ...[
            const SizedBox(height: 2),
            for (final item in a.items) _Item(item: item, onOpen: onOpen),
          ],
          if (a.question != null && a.question!.prompt != a.text) ...[
            const SizedBox(height: 8),
            Text(
              a.question!.prompt,
              style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900),
            ),
          ],
          if (a.actions.any((x) => routeForAssistantLink(x.url) != null)) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                for (final act in a.actions)
                  if (routeForAssistantLink(act.url) != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, Touch.primary),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        foregroundColor: C.brand500,
                        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      onPressed: () => onOpen(act.url),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: Text(act.label)),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded, size: 15),
                        ],
                      ),
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

const _factTones = [
  FloodPill.blue,
  FloodPill.violet,
  FloodPill.teal,
  FloodPill.amber,
  FloodPill.pink,
];

class _Fact extends StatelessWidget {
  const _Fact({required this.fact, required this.tone});
  final AnswerFact fact;
  final ({Color bg, Color fg}) tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            fact.value,
            style: TextStyle(
              fontFamily: Fonts.display,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: tone.fg,
            ),
          ),
          Text(
            fact.label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF5F6889)),
          ),
        ],
      ),
    );
  }
}

/// A result inside an answer — the design's mini job card: an initials tile,
/// the title, its meta line, and the server's tag on the right.
class _Item extends StatelessWidget {
  const _Item({required this.item, required this.onOpen});
  final AnswerItem item;
  final void Function(String? url) onOpen;

  @override
  Widget build(BuildContext context) {
    final tappable = routeForAssistantLink(item.url) != null;
    // The employer, where the meta line leads with it ("Acme Ltd · 4 - 7
    // LPA"); otherwise the title. Only ever text the server sent.
    final who = (item.meta ?? '').split(' · ').first.trim();
    final initialsOf = who.isEmpty ? item.title : who;
    const radius = BorderRadius.all(Radius.circular(14));
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Fx.page,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: tappable ? () => onOpen(item.url) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                FloodInitials(
                  name: initialsOf,
                  colors: FloodInitials.gradients[(toneOf(initialsOf) - 1) % FloodInitials.gradients.length],
                  size: 34,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink900),
                      ),
                      if (item.meta != null)
                        Text(item.meta!, style: const TextStyle(fontSize: 11, color: C.ink500)),
                      if (item.note != null)
                        Text(item.note!, style: const TextStyle(fontSize: 11, color: C.ink500)),
                    ],
                  ),
                ),
                if (item.tag != null) ...[
                  const SizedBox(width: 6),
                  Tag.tone(item.tag!),
                ],
                if (tappable) const Icon(Icons.chevron_right_rounded, color: C.ink400, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A suggestion: a pastel pill in the colour its text hashes to, so the same
/// suggestion wears the same colour every time.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(toneOf(label));
    return Semantics(
      button: true,
      child: Material(
        color: t.wash,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              child: Text(
                label,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The white sheet at the foot: a sunk field and the gradient send button.
class _InputBar extends StatelessWidget {
  const _InputBar({required this.controller, required this.busy, required this.onSend});

  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(14, 12, 14, 12 + bottom),
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x140B1430), blurRadius: 30, offset: Offset(0, -10))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: assistantMaxInput,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: onSend,
              style: const TextStyle(fontSize: 14, color: C.ink900),
              decoration: InputDecoration(
                hintText: 'Ask about jobs, your profile or applications',
                hintStyle: const TextStyle(fontSize: 14, color: C.ink400),
                counterText: '',
                filled: true,
                fillColor: Fx.sunk,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFFC9D6FF), width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Send',
            child: Semantics(
              button: true,
              enabled: !busy,
              child: Opacity(
                opacity: busy ? .5 : 1,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [C.brand500, C.violet500],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(color: Color(0x59275DF5), blurRadius: 20, offset: Offset(0, 8)),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: busy ? null : () => onSend(controller.text),
                      child: const Icon(Icons.send_rounded, size: 21, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
