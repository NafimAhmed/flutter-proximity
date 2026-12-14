import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

void main() => runApp(const ScannerApp());

class ScannerApp extends StatelessWidget {
  const ScannerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Proximity Card Scanner',
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF006B66)),
    home: const ScannerPage(),
  );
}

class CardRead {
  const CardRead(this.id, this.source, this.technology, this.time, {this.decimal});
  final String id, source, technology;
  final String? decimal;
  final DateTime time;
}

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});
  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> with WidgetsBindingObserver {
  final _usb = TextEditingController();
  final _focus = FocusNode();
  final _history = <CardRead>[];
  Timer? _timer;
  bool _usbMode = false, _busy = false, _session = false;
  int _generation = 0;
  String _status = 'Choose a reader and scan a card.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && (_busy || _session)) {
      unawaited(_stop('Scan stopped. Tap Start NFC scan to resume.'));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _timer?.cancel();
    if (_session) unawaited(NfcManager.instance.stopSession().catchError((Object _) {}));
    _usb.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(CardRead card) {
    if (!mounted) return;
    setState(() {
      _history.insert(0, card);
      if (_history.length > 100) _history.removeLast();
      _status = 'Card ID captured.';
    });
    HapticFeedback.mediumImpact();
  }

  Future<void> _stop(String message) async {
    ++_generation;
    _timer?.cancel();
    final hadSession = _session;
    _session = false;
    if (mounted) setState(() { _busy = true; _status = message; });
    try {
      if (hadSession) await NfcManager.instance.stopSession();
    } catch (e) {
      if (mounted) setState(() => _status = '$message (Reader stop error: $e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (_busy || _session) return;
    final generation = ++_generation;
    setState(() { _busy = true; _status = 'Checking NFC…'; });
    try {
      final availability = await NfcManager.instance.checkAvailability();
      if (!mounted || generation != _generation) return;
      if (availability != NfcAvailability.enabled) {
        setState(() { _busy = false; _status = 'NFC unavailable or disabled. Enable NFC in Android settings.'; });
        return;
      }
      _session = true;
      await NfcManager.instance.startSession(
        pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693, NfcPollingOption.iso18092},
        onDiscovered: (tag) async {
          if (!mounted || !_session || generation != _generation) return;
          final android = NfcTagAndroid.from(tag);
          if (android == null || android.id.isEmpty) {
            await _stop('Tag detected, but no readable ID was returned.');
            return;
          }
          final hex = android.id.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
          final tech = android.techList.map((t) => t.split('.').last).join(', ');
          final decimal = BigInt.parse(hex, radix: 16).toString();
          await _stop('Card detected.');
          _add(CardRead(hex, 'Built-in NFC', tech, DateTime.now(), decimal: decimal));
        },
      );
      if (!mounted || generation != _generation) return;
      setState(() { _busy = false; _status = 'Hold a 13.56 MHz card against the back of your phone.'; });
      _timer = Timer(const Duration(seconds: 20), () {
        if (mounted && _session && generation == _generation) {
          unawaited(_stop('No NFC card detected. A 125 kHz card requires an external reader.'));
        }
      });
    } catch (e) {
      if (mounted && generation == _generation) await _stop('NFC error: $e');
    }
  }

  void _captureUsb(String input) {
    final id = input.trim();
    if (id.isEmpty) return;
    _add(CardRead(id, 'External reader / text input', 'Reader output (frequency and protocol not verified)', DateTime.now()));
    _usb.clear();
    _focus.requestFocus();
  }

  void _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Card ID copied')));
  }

  String _time(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}  ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final latest = _history.isEmpty ? null : _history.first;
    return Scaffold(
      appBar: AppBar(title: const Text('Proximity Card Scanner')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.nfc), label: Text('Phone NFC')),
            ButtonSegment(value: true, icon: Icon(Icons.usb), label: Text('USB reader')),
          ],
          selected: {_usbMode},
          onSelectionChanged: _busy || _session ? null : (s) {
            setState(() { _usbMode = s.first; _status = _usbMode ? 'Connect a compatible USB HID reader and focus the field.' : 'Ready to scan NFC cards.'; });
            if (_usbMode) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _usbMode) _focus.requestFocus(); }); }
            else { _focus.unfocus(); }
          },
        ),
        const SizedBox(height: 20),
        Card(color: colors.primaryContainer, child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
          Icon(_usbMode ? Icons.usb : Icons.contactless, size: 64, color: colors.onPrimaryContainer),
          const SizedBox(height: 12),
          Text(_usbMode ? 'External RFID reader' : '13.56 MHz NFC', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 10), Text(_status, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (!_usbMode) ...[
            FilledButton.icon(onPressed: _busy ? null : _session ? () => _stop('Scan cancelled.') : _start,
              icon: Icon(_session ? Icons.stop_circle_outlined : Icons.nfc), label: Text(_session ? 'Stop scan' : 'Start NFC scan')),
            if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          ] else ...[
            TextField(controller: _usb, focusNode: _focus, autocorrect: false, enableSuggestions: false,
              textInputAction: TextInputAction.done, onSubmitted: _captureUsb,
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Reader output / Card ID', hintText: 'Scan a card here')),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => _captureUsb(_usb.text), child: const Text('Capture ID')),
            const SizedBox(height: 8),
            const Text('Use a keyboard-emulating reader. If it sends Enter, capture is automatic; otherwise tap Capture ID. Manual input is also accepted.', textAlign: TextAlign.center),
          ],
        ]))),
        const SizedBox(height: 16),
        if (latest != null) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('LATEST CARD', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          SelectableText(latest.id, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          Text(latest.source), Text(latest.technology),
          if (latest.decimal != null) SelectableText('Decimal (UID byte order): ${latest.decimal}'),
          Text(_time(latest.time)),
          TextButton.icon(onPressed: () => _copy(latest.id), icon: const Icon(Icons.copy), label: const Text('Copy Card ID')),
        ]))),
        const SizedBox(height: 12),
        Row(children: [Expanded(child: Text('Scan history (${_history.length})', style: Theme.of(context).textTheme.titleMedium)),
          TextButton(onPressed: _history.isEmpty ? null : () => setState(_history.clear), child: const Text('Clear'))]),
        const Text('History is stored only in this app session.'),
        if (_history.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No cards scanned yet.'))),
        ..._history.map((card) => ListTile(contentPadding: EdgeInsets.zero, leading: Icon(card.decimal == null ? Icons.usb : Icons.nfc),
          title: Text(card.id), subtitle: Text('${card.source}\n${_time(card.time)}'), isThreeLine: true,
          trailing: IconButton(icon: const Icon(Icons.copy), tooltip: 'Copy ID', onPressed: () => _copy(card.id)))),
        const SizedBox(height: 12),
        const Text('Card IDs alone are not secure authentication. Only scan cards you are authorized to use.'),
      ])),
    );
  }
}
