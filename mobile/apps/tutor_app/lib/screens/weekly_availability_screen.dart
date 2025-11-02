import 'package:flutter/material.dart';
import 'package:tutorat_core/services/api_service.dart';

class WeeklyAvailabilityScreen extends StatefulWidget {
  const WeeklyAvailabilityScreen({super.key});

  @override
  State<WeeklyAvailabilityScreen> createState() => _WeeklyAvailabilityScreenState();
}

class _WeeklyAvailabilityScreenState extends State<WeeklyAvailabilityScreen> {
  final _api = ApiService();
  bool _loading = true; String? _err; String? _msg;

  // 7 jours
  final List<_DayModel> _days = List.generate(7, (i)=>_DayModel(i));

  @override
  void initState() { super.initState(); _prefill(); }

  Future<void> _prefill() async {
    try {
      final me = await _api.getCurrentUser();
      final avs = await _api.getTutorAvailabilities(me.id!); // [{id, day_of_week, start_time, end_time, is_online, is_in_person}]
      // reset
      for (final d in _days) { d.intervals.clear(); d.isOnline = true; d.isInPerson = true; }

      TimeOfDay _parse(String s) => TimeOfDay(hour: int.parse(s.substring(0,2)), minute: int.parse(s.substring(3,5)));

      // On remplit
      for (final a in avs) {
        final day = a['day_of_week'] as int;
        final d = _days[day];
        d.isOnline = d.isOnline && (a['is_online'] == true);
        d.isInPerson = d.isInPerson && (a['is_in_person'] == true);
        d.intervals.add(_Interval(_parse(a['start_time']), _parse(a['end_time'])));
      }
    } catch (e) {
      _err = e.toString();
    }
    setState(()=>_loading = false);
  }

  Future<void> _save() async {
    setState((){ _msg=null; _err=null; });
    try {
      // Construction payload attendu par /tutors/me/weekly-availability
      final payload = {
        'days': _days.map((d) => {
          'day_of_week': d.day,
          'is_online': d.isOnline,
          'is_in_person': d.isInPerson,
          'intervals': d.intervals.map((it)=> {
            'start_time': _fmt(it.start),
            'end_time': _fmt(it.end),
          }).toList(),
        }).toList()
      };
      await _api.updateWeeklyAvailability(payload);
      setState(()=>_msg='Planning enregistré');
    } catch (e) {
      setState(()=>_err = e.toString());
    }
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}:00';

  void _copyMondayToAll() {
    final src = _days[0];
    for (int i=1; i<7; i++) {
      _days[i].isOnline = src.isOnline;
      _days[i].isInPerson = src.isInPerson;
      _days[i].intervals
        ..clear()
        ..addAll(src.intervals.map((it)=>_Interval(it.start, it.end)));
    }
    setState((){});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lundi copié sur toute la semaine')));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Planning hebdo'),
        actions: [
          IconButton(
            tooltip: 'Copier Lundi → tous',
            onPressed: _copyMondayToAll,
            icon: const Icon(Icons.copy_all),
          ),
          IconButton(
            tooltip: 'Enregistrer',
            onPressed: _save,
            icon: const Icon(Icons.save),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: 7,
        separatorBuilder: (_, __)=>const SizedBox(height: 8),
        itemBuilder: (_, i) => _DayEditor(
          model: _days[i],
          onChanged: ()=> setState((){}),
        ),
      ),
      bottomNavigationBar: (_msg!=null || _err!=null)
        ? Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_msg ?? _err!, style: TextStyle(color: _err!=null? Colors.red : Colors.green)),
          )
        : null,
    );
  }
}

class _DayModel {
  final int day; // 0..6
  bool isOnline = true;
  bool isInPerson = true;
  final List<_Interval> intervals = [];
  _DayModel(this.day);
}

class _Interval {
  TimeOfDay start;
  TimeOfDay end;
  _Interval(this.start, this.end);
}

class _DayEditor extends StatelessWidget {
  final _DayModel model;
  final VoidCallback onChanged;
  const _DayEditor({required this.model, required this.onChanged});

  String get _label => ['Lundi','Mardi','Mercredi','Jeudi','Vendredi','Samedi','Dimanche'][model.day];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_label, style: const TextStyle(fontWeight: FontWeight.bold)),
          Row(children: [
            Expanded(child: CheckboxListTile(
              value: model.isOnline,
              onChanged: (v){ model.isOnline = v??true; onChanged(); },
              title: const Text('En ligne'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            )),
            Expanded(child: CheckboxListTile(
              value: model.isInPerson,
              onChanged: (v){ model.isInPerson = v??true; onChanged(); },
              title: const Text('Présentiel'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            )),
          ]),
          const SizedBox(height: 8),
          Column(
            children: [
              for (int i=0; i<model.intervals.length; i++)
                _IntervalEditor(
                  interval: model.intervals[i],
                  onRemove: () { model.intervals.removeAt(i); onChanged(); },
                  onChanged: onChanged,
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: (){
                    model.intervals.add(_Interval(const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 12, minute: 0)));
                    onChanged();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter un créneau'),
                ),
              ),
            ],
          ),
        ]),
      ),
    );
  }
}

class _IntervalEditor extends StatelessWidget {
  final _Interval interval;
  final VoidCallback onRemove;
  final VoidCallback onChanged;
  const _IntervalEditor({required this.interval, required this.onRemove, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(child: OutlinedButton(
          onPressed: () async {
            final picked = await showTimePicker(context: context, initialTime: interval.start);
            if (picked!=null) { interval.start = picked; onChanged(); }
          },
          child: Text('Début ${interval.start.format(context)}'),
        )),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(
          onPressed: () async {
            final picked = await showTimePicker(context: context, initialTime: interval.end);
            if (picked!=null) { interval.end = picked; onChanged(); }
          },
          child: Text('Fin ${interval.end.format(context)}'),
        )),
        IconButton(onPressed: onRemove, icon: const Icon(Icons.delete_outline)),
      ]),
    );
  }
}
