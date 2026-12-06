import 'package:flutter/material.dart';

import '../models/models.dart';
import 'common.dart';

class RecordField {
  const RecordField(
    this.key,
    this.label, {
    this.kind = 'text',
    this.choices = const {},
    this.required = true,
  });
  final String key, label, kind;
  final Map<String, String> choices;
  final bool required;
}

Future<Map<String, dynamic>?> editRecord(
  BuildContext context,
  String title,
  List<RecordField> fields, {
  Map<String, dynamic> initial = const {},
}) => openPage(
  context,
  RecordEditor(title: title, fields: fields, initial: initial),
);

class RecordEditor extends StatefulWidget {
  const RecordEditor({
    super.key,
    required this.title,
    required this.fields,
    this.initial = const {},
  });
  final String title;
  final List<RecordField> fields;
  final Map<String, dynamic> initial;
  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
  final form = GlobalKey<FormState>();
  final values = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      final v = widget.initial[f.key];
      values[f.key] = v;
      if (f.kind == 'bool') {
        values[f.key] = v == true;
        continue;
      }
      if (f.choices.isNotEmpty) {
        values[f.key] = f.choices.containsKey(v) ? v : f.choices.keys.first;
        continue;
      }
      controllers[f.key] = TextEditingController(
        text: v == null
            ? ''
            : f.kind == 'money' && v is int
            ? moneyInput(v)
            : '$v',
      );
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            for (final f in widget.fields) {
              final c = controllers[f.key];
              if (c == null) continue;
              final v = c.text.trim();
              values[f.key] = v.isEmpty
                  ? null
                  : f.kind == 'money'
                  ? parseMoney(v)
                  : f.kind == 'integer'
                  ? int.parse(v)
                  : v;
            }
            Navigator.pop(context, values);
          },
          child: const Text('Save'),
        ),
      ),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final f in widget.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: f.kind == 'bool'
                  ? SwitchListTile(
                      title: Text(f.label),
                      value: values[f.key] == true,
                      onChanged: (v) => setState(() => values[f.key] = v),
                    )
                  : f.choices.isNotEmpty
                  ? DropdownButtonFormField<String>(
                      initialValue: values[f.key] as String?,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: f.label),
                      items: [
                        for (final v in f.choices.entries)
                          DropdownMenuItem(value: v.key, child: Text(v.value)),
                      ],
                      onChanged: (v) => values[f.key] = v,
                    )
                  : TextFormField(
                      controller: controllers[f.key],
                      decoration: InputDecoration(
                        labelText: f.label,
                        suffixIcon: f.kind == 'date'
                            ? const Icon(Icons.calendar_month)
                            : null,
                      ),
                      readOnly: f.kind == 'date',
                      maxLines: f.kind == 'multiline' ? 3 : 1,
                      keyboardType: f.kind == 'money'
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : f.kind == 'integer'
                          ? TextInputType.number
                          : f.kind == 'url'
                          ? TextInputType.url
                          : TextInputType.text,
                      onTap: f.kind != 'date'
                          ? null
                          : () async {
                              final d = await showDatePicker(
                                context: context,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                                initialDate:
                                    DateTime.tryParse(
                                      controllers[f.key]!.text,
                                    ) ??
                                    indiaNow(),
                              );
                              if (d != null) {
                                controllers[f.key]!.text = dayKey(d);
                              }
                            },
                      validator: (v) {
                        final text = (v ?? '').trim();
                        if (text.isEmpty) return f.required ? 'Required' : null;
                        if (f.kind == 'money') {
                          try {
                            parseMoney(text);
                          } on FormatException {
                            return 'Enter a positive amount with up to two decimals';
                          }
                        }
                        if (f.kind == 'integer' &&
                            (int.tryParse(text) == null ||
                                int.parse(text) < 1)) {
                          return 'Enter a positive whole number';
                        }
                        if (f.kind == 'date' &&
                            DateTime.tryParse(text) == null) {
                          return 'Choose a valid date';
                        }
                        if (f.kind == 'url' &&
                            ![
                              'https',
                              'http',
                            ].contains(Uri.tryParse(text)?.scheme)) {
                          return 'Enter an http or https link';
                        }
                        return null;
                      },
                    ),
            ),
        ],
      ),
    ),
  );
}
