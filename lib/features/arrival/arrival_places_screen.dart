import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../core/localization.dart';
import 'arrival_places.dart';

/// Lists my arrival places and lets me add one at where I am now, or remove
/// one. The places stay on this phone.
class ArrivalPlacesScreen extends StatelessWidget {
  const ArrivalPlacesScreen({super.key, required this.places});

  final ArrivalPlaces places;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr(context, uz: 'Yetib kelish joylari', en: 'Arrival places'),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: Text(tr(context, uz: 'Joy qo‘shish', en: 'Add a place')),
      ),
      body: ListenableBuilder(
        listenable: places,
        builder: (context, _) {
          if (places.isEmpty) {
            return _Empty();
          }
          final items = places.places;
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final place = items[i];
              return ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(place.name),
                subtitle: Text(
                  tr(
                    context,
                    uz: '${place.radiusMeters.round()} m ichida',
                    en: 'within ${place.radiusMeters.round()} m',
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: tr(context, uz: 'O‘chirish', en: 'Remove'),
                  onPressed: () => places.remove(place.id),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _AddPlaceSheet(places: places),
    );
  }
}

class _Empty extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.pin_drop_outlined, size: 48),
            const SizedBox(height: 12),
            Text(
              tr(
                context,
                uz:
                    'Hali joy yo‘q. Uyingiz yoki ishingizda turib "Joy '
                    'qo‘shish"ni bosing. Juftingiz o‘sha yerga yetganda, '
                    'ilova ochiq bo‘lsa, sizga bildiradi.',
                en:
                    'No places yet. Stand at your home or work and tap "Add '
                    'a place". When your partner reaches it, this app tells '
                    'you while it is open.',
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddPlaceSheet extends StatefulWidget {
  const _AddPlaceSheet({required this.places});

  final ArrivalPlaces places;

  @override
  State<_AddPlaceSheet> createState() => _AddPlaceSheetState();
}

class _AddPlaceSheetState extends State<_AddPlaceSheet> {
  final _name = TextEditingController();
  double _radius = 150;
  LatLng? _point;
  bool _locating = false;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    final point = await _currentPosition();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _point = point;
      if (point == null) {
        _error = tr(
          context,
          uz:
              'Joylashuvni ololmadim. Telefon sozlamalarida joylashuvga '
              'ruxsat bering.',
          en: 'Could not read your position. Allow location in settings.',
        );
      }
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final point = _point;
    if (name.isEmpty || point == null) return;
    setState(() => _saving = true);
    await widget.places.add(
      name: name,
      point: point,
      radiusMeters: _radius,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _name.text.trim().isNotEmpty && _point != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, uz: 'Joy qo‘shish', en: 'Add a place'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr(context, uz: 'Nomi', en: 'Name'),
              hintText: tr(context, uz: 'Uy, ish, ...', en: 'Home, work, ...'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(tr(context, uz: 'Qancha yaqinda', en: 'How close')),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final meters in const [100.0, 150.0, 300.0, 500.0])
                ChoiceChip(
                  label: Text('${meters.round()} m'),
                  selected: _radius == meters,
                  onSelected: (_) => setState(() => _radius = meters),
                ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _locating ? null : _locate,
            icon: _locating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _point == null
                        ? Icons.my_location_outlined
                        : Icons.check_circle_outline,
                  ),
            label: Text(
              _point == null
                  ? tr(
                      context,
                      uz: 'Hozirgi joylashuvim',
                      en: 'Use my current location',
                    )
                  : tr(
                      context,
                      uz: 'Joylashuv olindi',
                      en: 'Location captured',
                    ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: ready && !_saving ? _save : null,
            child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
          ),
        ],
      ),
    );
  }
}

/// Reads where this phone is now, or null when location is off or refused.
Future<LatLng?> _currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition();
    return LatLng(position.latitude, position.longitude);
  } catch (_) {
    return null;
  }
}
