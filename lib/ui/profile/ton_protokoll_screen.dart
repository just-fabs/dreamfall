// A5b Ton-Protokoll (nur Eltern, hinter der Eltern-Sperre; D17): zeigt die
// letzten ~600 Ton-Ereignisse als Text und kopiert sie in die Zwischenablage,
// damit sie sich verschicken lassen. Nur im Speicher, kein Netzwerk.

import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ElternTonProtokollScreen extends StatefulWidget {
  const ElternTonProtokollScreen({
    super.key,
    required this.onZurueck,
    this.version = '',
  });

  final VoidCallback onZurueck;
  final String version;

  @override
  State<ElternTonProtokollScreen> createState() =>
      _ElternTonProtokollScreenState();
}

class _ElternTonProtokollScreenState extends State<ElternTonProtokollScreen> {
  bool _kopiert = false;

  Future<void> _kopieren() async {
    await Clipboard.setData(
      ClipboardData(text: TonProtokoll.alsText(version: widget.version)),
    );
    if (mounted) setState(() => _kopiert = true);
  }

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      return [
        ElternSeite(
          m: m,
          oben: [
            Row(
              children: [
                Expanded(
                  child: ElternBanderole(
                    s: s,
                    text: 'Ton-Protokoll',
                    breit: true,
                  ),
                ),
                SizedBox(width: 4 * s),
                ElternKnopf(
                  key: const ValueKey('protokoll-zurueck'),
                  s: s,
                  label: 'Zurück',
                  icon: Icons.close,
                  w: 18,
                  h: 18,
                  onTap: widget.onZurueck,
                ),
              ],
            ),
            SizedBox(height: 6 * s),
            Row(
              children: [
                Expanded(
                  child: ElternKnopf(
                    key: const ValueKey('protokoll-kopieren'),
                    s: s,
                    label: _kopiert ? 'Kopiert!' : 'Kopieren',
                    art: KnopfArt.primaer,
                    groesse: 0.8,
                    onTap: _kopieren,
                  ),
                ),
                SizedBox(width: 4 * s),
                Expanded(
                  child: ElternKnopf(
                    key: const ValueKey('protokoll-leeren'),
                    s: s,
                    label: 'Leeren',
                    groesse: 0.8,
                    onTap: () {
                      TonProtokoll.leeren();
                      setState(() => _kopiert = false);
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: 6 * s),
            ValueListenableBuilder<int>(
              valueListenable: TonProtokoll.aenderungen,
              builder: (context, _, _) {
                final e = TonProtokoll.ereignisse;
                return ElternKarte(
                  s: s,
                  dunkel: true,
                  padding: 2,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      e.isEmpty
                          ? 'Noch keine Ereignisse. Spiel ein Minigame '
                                '(z. B. die Spieluhr) und komm wieder.'
                          : e.reversed.map((x) => x.toString()).join('\n'),
                      key: const ValueKey('protokoll-text'),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 3.2 * s,
                        height: 1.3,
                        color: elternText,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ];
    },
  );
}
