import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class PassengerHomeTab extends StatefulWidget {
  final Map<String, dynamic> userData;

  const PassengerHomeTab({super.key, required this.userData});

  @override
  State<PassengerHomeTab> createState() => _PassengerHomeTabState();
}

class _PassengerHomeTabState extends State<PassengerHomeTab> {
  final Completer<GoogleMapController> _mapController = Completer();

  // Default camera: Lahore, Pakistan
  static const CameraPosition _defaultPosition = CameraPosition(
    target: LatLng(31.5204, 74.3587),
    zoom: 14.5,
  );

  MapType _mapType = MapType.normal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;

    final photoUrl = widget.userData['photoUrl'] as String?;
    final name = widget.userData['name'] ?? 'Passenger';

    return Stack(
      children: [
        // 1. Real Google Map
        GoogleMap(
          mapType: _mapType,
          initialCameraPosition: _defaultPosition,
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          style: isDark ? _darkMapStyle : null,
          onMapCreated: (GoogleMapController controller) {
            if (!_mapController.isCompleted) {
              _mapController.complete(controller);
            }
          },
        ),

        // 2. Floating Menu Button
        Positioned(
          top: topPadding + 12,
          left: 16,
          child: Builder(
            builder: (context) => Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FloatingActionButton(
                heroTag: 'menu_btn',
                backgroundColor: theme.scaffoldBackgroundColor,
                elevation: 0,
                mini: true,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                onPressed: () => Scaffold.of(context).openDrawer(),
                child: Icon(Icons.menu, color: theme.colorScheme.primary),
              ),
            ),
          ),
        ),

        // 3. Search Box
        Positioned(
          top: topPadding + 12,
          left: 76,
          right: 68,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor.withValues(alpha: isDark ? 0.95 : 1.0),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Pickup point',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              color: isDark ? Colors.grey[400] : const Color(0xFF64748B))),
                      const SizedBox(height: 2),
                      Text('Lahore, Pakistan',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                Icon(Icons.search, color: isDark ? Colors.grey[500] : const Color(0xFF94A3B8)),
              ],
            ),
          ),
        ),

        // 4. Profile Avatar (top-right) - shows signup photo
        Positioned(
          top: topPadding + 8,
          right: 16,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.primary, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              ],
            ),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: theme.colorScheme.primaryContainer,
              backgroundImage: photoUrl != null && photoUrl.isNotEmpty
                  ? NetworkImage(photoUrl) as ImageProvider
                  : const AssetImage('lib/assets/images/passenger.png'),
              child: photoUrl == null || photoUrl.isEmpty
                  ? Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'P',
                      style: TextStyle(
                          color: theme.colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 16),
                    )
                  : null,
            ),
          ),
        ),

        // 5. Map type toggle + My Location buttons
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.45,
          right: 16,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                        blurRadius: 12,
                        offset: const Offset(0, 4))
                  ],
                ),
                child: FloatingActionButton(
                  heroTag: 'map_type_btn',
                  backgroundColor: theme.scaffoldBackgroundColor,
                  elevation: 0,
                  mini: true,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onPressed: () {
                    setState(() {
                      _mapType = _mapType == MapType.normal ? MapType.hybrid : MapType.normal;
                    });
                  },
                  child: Icon(Icons.layers_outlined, color: theme.colorScheme.primary),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                        blurRadius: 12,
                        offset: const Offset(0, 4))
                  ],
                ),
                child: FloatingActionButton(
                  heroTag: 'location_btn',
                  backgroundColor: theme.scaffoldBackgroundColor,
                  elevation: 0,
                  mini: true,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onPressed: () async {
                    final controller = await _mapController.future;
                    controller.animateCamera(CameraUpdate.newCameraPosition(_defaultPosition));
                  },
                  child: Icon(Icons.my_location, color: theme.colorScheme.primary),
                ),
              ),
            ],
          ),
        ),

        // 6. Center Map Pin
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 60.0),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                          color: theme.colorScheme.primary.withValues(alpha: 0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 4))
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // 7. Draggable Bottom Sheet
        _buildBottomSheet(isDark, theme),
      ],
    );
  }

  Widget _buildBottomSheet(bool isDark, ThemeData theme) {
    return DraggableScrollableSheet(
      initialChildSize: 0.42,
      minChildSize: 0.25,
      maxChildSize: 0.85,
      snap: true,
      snapSizes: const [0.42, 0.85],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, -4))
            ],
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag Handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(
                        color: isDark ? Colors.grey[700] : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),

                // Toll Road Warning
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? theme.colorScheme.primary.withValues(alpha: 0.15)
                          : const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: isDark
                              ? theme.colorScheme.primary.withValues(alpha: 0.3)
                              : const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                              shape: BoxShape.circle),
                          child: const Icon(Icons.toll, color: Color(0xFFD97706), size: 20),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            'Toll roads aren\'t included in the fare. Please pay them separately.',
                            style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF1E3A8A),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Vehicle Types
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _buildVehicleOption('Ride', 'lib/assets/images/car.png', isSelected: false),
                      const SizedBox(width: 12),
                      _buildVehicleOption('Rickshaw', 'lib/assets/images/car.png',
                          icon: Icons.electric_rickshaw, isSelected: false),
                      const SizedBox(width: 12),
                      _buildVehicleOption('Moto', 'lib/assets/images/car.png',
                          icon: Icons.two_wheeler, isSelected: false),
                      const SizedBox(width: 12),
                      _buildVehicleOption('City to City', 'lib/assets/images/car.png', isSelected: true),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Search Destination Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search, color: theme.colorScheme.primary, size: 22),
                        const SizedBox(width: 12),
                        Text('Where to & for how much?',
                            style: TextStyle(
                                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Quick Actions
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildActionItem(Icons.schedule, 'Scheduled', subtitle: 'Day 6:00 PM'),
                      _buildActionItem(Icons.add_location_alt_outlined, 'Add Stop'),
                      _buildActionItem(Icons.card_giftcard, 'Promotions'),
                      _buildActionItem(Icons.history, 'Ride History'),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Promo Cards
                Container(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: _buildPromoCard(title: 'Share your ride', imagePath: 'lib/assets/images/share.png', height: 120)),
                          const SizedBox(width: 12),
                          Expanded(child: _buildPromoCard(title: 'Request a car', imagePath: 'lib/assets/images/car.png', height: 120)),
                          const SizedBox(width: 12),
                          Expanded(child: _buildPromoCard(title: 'Send a parcel', imagePath: 'lib/assets/images/percel.png', height: 120)),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 3,
                            child: ElevatedButton(
                              onPressed: () {},
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              child: const Text('Confirm & Go',
                                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.credit_card,
                                        size: 16, color: isDark ? Colors.grey[400] : const Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text('Visa 4242',
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('Rs. 500 - Rs. 700',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: theme.colorScheme.primary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildVehicleOption(String title, String imagePath, {IconData? icon, required bool isSelected}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          width: 86,
          height: 60,
          decoration: BoxDecoration(
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.15)
                : (isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isSelected ? theme.colorScheme.primary : Colors.transparent, width: 2),
          ),
          child: icon != null
              ? Icon(icon, size: 28, color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface)
              : Padding(padding: const EdgeInsets.all(8.0), child: Image.asset(imagePath, fit: BoxFit.contain)),
        ),
        const SizedBox(height: 8),
        Text(title,
            style: TextStyle(
                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12)),
      ],
    );
  }

  Widget _buildActionItem(IconData icon, String title, {String? subtitle}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle),
            child: Icon(icon, color: theme.colorScheme.primary, size: 24),
          ),
          const SizedBox(height: 8),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: theme.colorScheme.onSurface)),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
            ),
        ],
      ),
    );
  }

  Widget _buildPromoCard({required String title, required String imagePath, required double height}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: theme.colorScheme.onSurface)),
          const Spacer(),
          Align(
            alignment: Alignment.bottomRight,
            child: Image.asset(imagePath, height: height * 0.45, fit: BoxFit.contain),
          ),
        ],
      ),
    );
  }
}

// Dark map style JSON
const String _darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d2c4d"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8ec3b9"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#1a3646"}]},
  {"featureType": "administrative.country", "elementType": "geometry.stroke", "stylers": [{"color": "#4b6878"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#304a7d"}]},
  {"featureType": "road", "elementType": "geometry.stroke", "stylers": [{"color": "#255763"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#98a5be"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#2c6675"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0e1626"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4e6d70"}]}
]
''';