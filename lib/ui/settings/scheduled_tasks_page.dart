/// Settings → Scheduled tasks: the list (on/off, run now, result chat,
/// delete) and the task editor.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/scheduled_tasks.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../chat/persona_picker.dart';
import '../theme.dart';
import 'settings_widgets.dart';

String _time(BuildContext context, int h, int m) => MaterialLocalizations.of(context).formatTimeOfDay(
  TimeOfDay(hour: h, minute: m),
  alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
);

String _when(BuildContext context, DateTime d) => '${MaterialLocalizations.of(context).formatMediumDate(d)} ${_time(context, d.hour, d.minute)}';

String _every(L l, int minutes) => minutes % 60 == 0 ? l.taskHours(minutes ~/ 60) : l.taskMinutes(minutes);

/// "Daily at 08:00", "Every Monday at 09:30", "Every 2 hours", "Once, …".
String taskSummary(BuildContext context, ScheduledTask t) {
  final l = L.of(context);
  return switch (t.kind) {
    ScheduleKind.once => l.taskSummaryOnce(t.at == null ? '—' : _when(context, t.at!)),
    ScheduleKind.interval => l.taskSummaryInterval(_every(l, t.intervalMinutes)),
    ScheduleKind.daily => l.taskSummaryDaily(_time(context, t.hour, t.minute)),
    ScheduleKind.weekly => l.taskSummaryWeekly(l.taskWeekday('d${t.weekday}'), _time(context, t.hour, t.minute)),
  };
}

class ScheduledTasksPage extends StatelessWidget {
  final AppState state;
  const ScheduledTasksPage({super.key, required this.state});

  void _open(BuildContext context, ScheduledTask? t) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => TaskEditPage(state: state, task: t),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final items = state.tasks.items;
        return Scaffold(
          appBar: AppBar(title: Text(l.scheduledTasks)),
          floatingActionButton: items.length >= kMaxTasks
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('task-add'),
                  onPressed: () => _open(context, null),
                  icon: const Icon(Icons.add_alarm_rounded),
                  label: Text(l.taskAdd),
                ),
          body: ListView(
            padding: EdgeInsets.only(top: 4, bottom: 96 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 18),
                child: Text(l.tasksIntro, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(l.tasksEmpty, style: TextStyle(color: pal.muted)),
                  ),
                )
              else
                SettingsGroup(
                  children: [for (final t in items) _TaskTile(state: state, task: t, onOpen: () => _open(context, t))],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TaskTile extends StatelessWidget {
  final AppState state;
  final ScheduledTask task;
  final VoidCallback onOpen;
  const _TaskTile({required this.state, required this.task, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final t = task;
    final busy = state.taskRunning(t.id);
    final persona = state.personaById(t.personaId);
    final last = busy
        ? l.taskRunning
        : t.lastRunAt == null
        ? l.taskNeverRun
        : l.taskLastRun(_when(context, t.lastRunAt!), l.taskStatus(t.lastStatus?.name ?? 'ok'));
    return ListTile(
      key: ValueKey('task-${t.id}'),
      leading: SizedBox(
        width: 36,
        child: Center(child: Text(persona.mark, style: const TextStyle(fontSize: 22))),
      ),
      title: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${taskSummary(context, t)}\n$last', maxLines: 3, overflow: TextOverflow.ellipsis),
      isThreeLine: true,
      onTap: onOpen,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: '${t.name}: ${l.taskEnabled}',
            child: Switch(
              key: ValueKey('task-switch-${t.id}'),
              value: t.enabled,
              onChanged: (on) async {
                final messenger = ScaffoldMessenger.of(context);
                final ok = await state.setTaskEnabled(t.id, on);
                if (!ok && on) messenger.showSnackBar(SnackBar(content: Text(t.kind == ScheduleKind.once ? l.taskPastTime : l.taskScheduleFailed)));
              },
            ),
          ),
          PopupMenuButton<String>(
            key: ValueKey('task-menu-${t.id}'),
            onSelected: (v) => _act(context, v),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'run', enabled: !busy, child: Text(l.taskRunNow)),
              if (t.chatId != null && state.chats.containsKey(t.chatId)) PopupMenuItem(value: 'chat', child: Text(l.taskOpenChat)),
              PopupMenuItem(value: 'delete', child: Text(l.taskDelete)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _act(BuildContext context, String v) async {
    final l = L.of(context);
    switch (v) {
      case 'run':
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.taskRunStarted)));
        unawaited(state.runScheduledTask(task.id, defaultPrompt: l.defaultSystemPrompt));
      case 'chat':
        final id = task.chatId;
        if (id == null || !state.chats.containsKey(id)) return;
        state.openChat(id);
        Navigator.of(context).popUntil((r) => r.isFirst);
      case 'delete':
        if (await confirm(context, l.taskDeleteQ(task.name), l.taskDelete)) await state.deleteTask(task.id);
    }
  }
}

/// Adds ([task] null) or edits one task. Saved only with the Save button.
class TaskEditPage extends StatefulWidget {
  final AppState state;
  final ScheduledTask? task;
  const TaskEditPage({super.key, required this.state, this.task});

  @override
  State<TaskEditPage> createState() => _TaskEditPageState();
}

class _TaskEditPageState extends State<TaskEditPage> {
  late final ScheduledTask _t =
      widget.task?.copy() ?? ScheduledTask(name: '', prompt: '', personaId: widget.state.newChatPersonaId, at: DateTime.now().add(const Duration(hours: 1)));
  late final TextEditingController _name = TextEditingController(text: _t.name);
  late final TextEditingController _prompt = TextEditingController(text: _t.prompt);
  bool _nameError = false;
  bool _promptError = false;
  bool _pastError = false;

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = L.of(context);
    final name = _name.text.trim();
    final prompt = _prompt.text.trim();
    final past = _t.kind == ScheduleKind.once && _t.enabled && nextRun(_t, DateTime.now()) == null;
    setState(() {
      _nameError = name.isEmpty;
      _promptError = prompt.isEmpty;
      _pastError = past;
    });
    if (name.isEmpty || prompt.isEmpty || past) return;
    _t
      ..name = name
      ..prompt = prompt;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await widget.state.saveTask(_t);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(l.taskScheduleFailed)));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickTime() async {
    final initial = _t.kind == ScheduleKind.once && _t.at != null ? TimeOfDay.fromDateTime(_t.at!) : TimeOfDay(hour: _t.hour, minute: _t.minute);
    final r = await showTimePicker(context: context, initialTime: initial);
    if (r == null || !mounted) return;
    setState(() {
      _pastError = false;
      if (_t.kind == ScheduleKind.once) {
        final d = _t.at ?? DateTime.now();
        _t.at = DateTime(d.year, d.month, d.day, r.hour, r.minute);
      } else {
        _t
          ..hour = r.hour
          ..minute = r.minute;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = _t.at ?? now;
    final r = await showDatePicker(
      context: context,
      initialDate: d.isBefore(now) ? now : d,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 366)),
    );
    if (r == null || !mounted) return;
    setState(() {
      _pastError = false;
      _t.at = DateTime(r.year, r.month, r.day, d.hour, d.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final s = widget.state;
    final personaId = s.personaById(_t.personaId).id;
    final intervals = {...kTaskIntervals, _t.intervalMinutes}.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? l.taskAdd : l.taskEdit),
        actions: [
          TextButton(key: const ValueKey('task-save'), onPressed: _save, child: Text(l.save)),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          TextField(
            key: const ValueKey('task-name'),
            controller: _name,
            maxLength: kMaxTaskNameChars,
            decoration: InputDecoration(labelText: l.taskName, errorText: _nameError ? l.taskNameRequired : null),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('task-prompt'),
            controller: _prompt,
            minLines: 3,
            maxLines: 10,
            maxLength: kMaxTaskPromptChars,
            decoration: InputDecoration(
              labelText: l.taskPrompt,
              hintText: l.taskPromptHint,
              alignLabelWithHint: true,
              errorText: _promptError ? l.taskPromptRequired : null,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const ValueKey('task-persona'),
            initialValue: personaId,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.personaPick),
            items: [
              for (final p in s.personas)
                DropdownMenuItem(
                  value: p.id,
                  child: Text('${p.mark}  ${personaLabel(l, p)}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _t.personaId = v ?? personaId),
          ),
          const SizedBox(height: 20),
          Text(
            l.taskSchedule,
            style: TextStyle(fontWeight: FontWeight.w700, color: pal.text),
          ),
          const SizedBox(height: 8),
          SegmentedButton<ScheduleKind>(
            key: const ValueKey('task-kind'),
            showSelectedIcon: false,
            segments: [for (final k in ScheduleKind.values) ButtonSegment(value: k, label: Text(l.taskKind(k.name)))],
            selected: {_t.kind},
            onSelectionChanged: (v) => setState(() {
              _t.kind = v.first;
              _pastError = false;
            }),
          ),
          const SizedBox(height: 8),
          if (_t.kind == ScheduleKind.once)
            ListTile(
              key: const ValueKey('task-date'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l.taskDate),
              trailing: Text(_t.at == null ? '—' : MaterialLocalizations.of(context).formatMediumDate(_t.at!)),
              onTap: _pickDate,
            ),
          if (_t.kind == ScheduleKind.weekly)
            DropdownButtonFormField<int>(
              key: const ValueKey('task-weekday'),
              initialValue: _t.weekday,
              decoration: InputDecoration(labelText: l.taskDay),
              items: [for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(l.taskWeekday('d$d')))],
              onChanged: (v) => setState(() => _t.weekday = v ?? _t.weekday),
            ),
          if (_t.kind == ScheduleKind.interval)
            DropdownButtonFormField<int>(
              key: const ValueKey('task-interval'),
              initialValue: _t.intervalMinutes,
              decoration: InputDecoration(labelText: l.taskEvery),
              items: [for (final m in intervals) DropdownMenuItem(value: m, child: Text(_every(l, m)))],
              onChanged: (v) => setState(() => _t.intervalMinutes = v ?? _t.intervalMinutes),
            )
          else
            ListTile(
              key: const ValueKey('task-time'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: Text(l.taskTime),
              trailing: Text(_t.kind == ScheduleKind.once && _t.at != null ? _time(context, _t.at!.hour, _t.at!.minute) : _time(context, _t.hour, _t.minute)),
              onTap: _pickTime,
            ),
          if (_pastError) Text(l.taskPastTime, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
          SwitchListTile(
            key: const ValueKey('task-network'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.taskNetwork),
            subtitle: Text(l.taskNetworkHint),
            value: _t.requireNetwork,
            onChanged: (v) => setState(() => _t.requireNetwork = v),
          ),
          SwitchListTile(
            key: const ValueKey('task-enabled'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.taskEnabled),
            value: _t.enabled,
            onChanged: (v) => setState(() {
              _t.enabled = v;
              _pastError = false;
            }),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_outlined, size: 18, color: pal.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l.taskUnattendedNote, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
