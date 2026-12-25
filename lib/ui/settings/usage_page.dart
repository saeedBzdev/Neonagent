import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/usage.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

/// Settings → Usage & cost: the usage line toggle and the user's own
/// per-model price table (USD per 1M tokens, empty by default).
class UsagePage extends StatelessWidget {
  final AppState state;
  const UsagePage({super.key, required this.state});

  bool _fa(BuildContext c) => Localizations.localeOf(c).languageCode == 'fa';

  String _usd(BuildContext c, double v) => L.of(c).usageCost(localDigits(_trim(v), fa: _fa(c)));

  static String _trim(double v) {
    var s = v.toStringAsFixed(6);
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    return s;
  }

  Future<void> _save(List<ModelPrice> prices) async {
    state.settings.prices = prices;
    await state.saveSettings();
  }

  Future<void> _edit(BuildContext context, {ModelPrice? existing}) async {
    final r = await showDialog<ModelPrice>(
      context: context,
      builder: (_) => PriceDialog(existing: existing, suggestions: [for (final p in state.providers) p.cleanModel]),
    );
    if (r == null) return;
    final list = [
      for (final p in state.settings.prices)
        if (p.model.toLowerCase() != r.model.toLowerCase() && (existing == null || p.model != existing.model)) p,
      r,
    ];
    await _save(list);
  }

  Future<void> _presets(BuildContext context) async {
    final l = L.of(context);
    final have = {for (final p in state.settings.prices) p.model.toLowerCase()};
    final open = [for (final p in kPricePresets) if (!have.contains(p.model.toLowerCase())) p];
    if (open.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.pricePresetsAllAdded)));
      return;
    }
    final pick = await showModalBottomSheet<ModelPrice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text(l.addPricePreset, style: Theme.of(ctx).textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(l.pricePresetsNote, style: Theme.of(ctx).textTheme.bodySmall),
              ),
              for (final p in open)
                ListTile(
                  key: ValueKey('preset-${p.model}'),
                  title: Text(p.model, textDirection: TextDirection.ltr),
                  subtitle: Text(l.pricePerM(_usd(ctx, p.input), _usd(ctx, p.output))),
                  trailing: const Icon(Icons.add_rounded),
                  onTap: () => Navigator.pop(ctx, p),
                ),
            ],
          ),
        ),
      ),
    );
    if (pick == null) return;
    await _save([...state.settings.prices, pick]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final st = state.settings;
        return Scaffold(
          appBar: AppBar(title: Text(l.usageSettings)),
          body: ListView(
            padding: EdgeInsets.only(top: Space.sm, bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              SettingsGroup(
                children: [
                  SwitchListTile(
                    key: const ValueKey('show-usage'),
                    secondary: const IconTile(Icons.data_usage_rounded),
                    title: Text(l.showUsage),
                    subtitle: Text(l.showUsageSub),
                    value: st.showUsage,
                    onChanged: (v) {
                      st.showUsage = v;
                      state.saveSettings();
                    },
                  ),
                ],
              ),
              SectionTitle(l.pricesTitle),
              SettingsGroup(
                children: [
                  if (st.prices.isEmpty)
                    ListTile(
                      key: const ValueKey('prices-empty'),
                      title: Text(l.pricesEmpty, style: TextStyle(color: pal.muted, fontSize: 14)),
                    ),
                  for (final p in st.prices)
                    ListTile(
                      key: ValueKey('price-${p.model}'),
                      title: Text(p.model, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(l.pricePerM(_usd(context, p.input), _usd(context, p.output))),
                      onTap: () => _edit(context, existing: p),
                      trailing: IconButton(
                        tooltip: l.delete,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _save([for (final x in st.prices) if (x.model != p.model) x]),
                      ),
                    ),
                  ListTile(
                    key: const ValueKey('add-price'),
                    leading: const IconTile(Icons.add_rounded),
                    title: Text(l.addPrice),
                    onTap: () => _edit(context),
                  ),
                  ListTile(
                    key: const ValueKey('add-price-preset'),
                    leading: const IconTile(Icons.playlist_add_rounded),
                    title: Text(l.addPricePreset),
                    onTap: () => _presets(context),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(Space.xxl, Space.md, Space.xl, 0),
                child: Text(l.pricesNote, style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.45)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Parses a price typed with Western or Persian/Arabic digits and either
/// decimal sign; null for anything that is not a finite number ≥ 0.
double? parsePrice(String s) {
  const fa = '۰۱۲۳۴۵۶۷۸۹', ar = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final ch in cleanConfigText(s).split('')) {
    final i = fa.indexOf(ch), j = ar.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (ch == '٫' || ch == ',') {
      b.write('.');
    } else if (ch == '\$' || ch == ' ') {
      continue;
    } else {
      b.write(ch);
    }
  }
  final v = double.tryParse(b.toString());
  if (v == null || !v.isFinite || v < 0) return null;
  return v;
}

class PriceDialog extends StatefulWidget {
  final ModelPrice? existing;
  final List<String> suggestions;
  const PriceDialog({super.key, this.existing, this.suggestions = const []});

  @override
  State<PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<PriceDialog> {
  late final TextEditingController _model = TextEditingController(text: widget.existing?.model ?? '');
  late final TextEditingController _in = TextEditingController(text: widget.existing == null ? '' : UsagePage._trim(widget.existing!.input));
  late final TextEditingController _out = TextEditingController(text: widget.existing == null ? '' : UsagePage._trim(widget.existing!.output));
  bool _tried = false;

  @override
  void dispose() {
    _model.dispose();
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  void _submit() {
    final m = cleanConfigText(_model.text);
    final i = parsePrice(_in.text), o = parsePrice(_out.text);
    if (m.isEmpty || i == null || o == null) {
      setState(() => _tried = true);
      return;
    }
    Navigator.pop(context, ModelPrice(model: m, input: i, output: o));
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final sugg = {for (final s in widget.suggestions) if (s.isNotEmpty) s}.toList();
    String? numErr(TextEditingController c) => _tried && parsePrice(c.text) == null ? l.priceInvalid : null;
    return AlertDialog(
      title: Text(widget.existing == null ? l.addPrice : l.editPrice),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('price-model'),
                controller: _model,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l.priceModel,
                  errorText: _tried && cleanConfigText(_model.text).isEmpty ? l.priceModelRequired : null,
                ),
              ),
              if (sugg.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xs,
                    children: [
                      for (final s in sugg)
                        ActionChip(
                          label: Text(s, textDirection: TextDirection.ltr),
                          onPressed: () => setState(() => _model.text = s),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: Space.md),
              TextField(
                key: const ValueKey('price-in'),
                controller: _in,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l.priceInput, errorText: numErr(_in)),
              ),
              const SizedBox(height: Space.md),
              TextField(
                key: const ValueKey('price-out'),
                controller: _out,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l.priceOutput, errorText: numErr(_out)),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(key: const ValueKey('price-save'), onPressed: _submit, child: Text(l.save)),
      ],
    );
  }
}
