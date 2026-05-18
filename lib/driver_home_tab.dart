import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/ride_request_service.dart';
import 'chat_screen.dart';
import 'package:zego_uikit/zego_uikit.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';
import 'main.dart'; // for getProfileImageProvider

class DriverHomeTab extends StatefulWidget {
  final Map<String, dynamic> userData;
  const DriverHomeTab({super.key, required this.userData});

  @override
  State<DriverHomeTab> createState() => _DriverHomeTabState();
}

class _DriverHomeTabState extends State<DriverHomeTab> {
  bool isOnline = false;
  final MapController _mapController = MapController();

  // Default camera: Lahore, Pakistan
  static const LatLng _defaultPosition = LatLng(31.5204, 74.3587);
  static const double _defaultZoom = 14.5;

  LatLng? _currentPosition;

  // Live ride-request listener state
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _requestsSub;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _activeRequests = [];
  final Set<String> _seenRequestIds = <String>{};

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _requestsSub?.cancel();
    super.dispose();
  }

  void _startListeningForRequests() {
    _requestsSub?.cancel();
    _requestsSub = RideRequestService().activeRequestsStream().listen((snap) {
      if (!mounted) return;
      setState(() {
        _activeRequests = snap.docs;
      });

      // Notify the driver of any brand-new request via a SnackBar.
      for (final doc in snap.docs) {
        if (_seenRequestIds.add(doc.id)) {
          final data = doc.data();
          final name = data['passengerName'] ?? 'A passenger';
          final pickup = (data['pickup'] is Map)
              ? (data['pickup']['address'] ?? '')
              : '';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF10B981),
              duration: const Duration(seconds: 4),
              content: Text(
                'New ride request from $name${pickup.isNotEmpty ? '\nPickup: $pickup' : ''}',
                style: const TextStyle(color: Colors.white),
              ),
              action: SnackBarAction(
                label: 'VIEW',
                textColor: Colors.white,
                onPressed: () => _focusOnRequest(doc),
              ),
            ),
          );
        }
      }
      // Drop ids that are no longer active so they re-notify if they come back.
      final currentIds = snap.docs.map((d) => d.id).toSet();
      _seenRequestIds.retainAll(currentIds);
    }, onError: (e) {
      debugPrint('Driver ride-requests stream error: $e');
    });
  }

  void _stopListeningForRequests() {
    _requestsSub?.cancel();
    _requestsSub = null;
    if (!mounted) return;
    setState(() {
      _activeRequests = [];
      _seenRequestIds.clear();
    });
  }

  LatLng? _passengerLatLng(Map<String, dynamic> data) {
    final live = data['liveLocation'];
    if (live is Map && live['lat'] is num && live['lng'] is num) {
      return LatLng((live['lat'] as num).toDouble(), (live['lng'] as num).toDouble());
    }
    final pickup = data['pickup'];
    if (pickup is Map && pickup['lat'] is num && pickup['lng'] is num) {
      return LatLng((pickup['lat'] as num).toDouble(), (pickup['lng'] as num).toDouble());
    }
    return null;
  }

  void _focusOnRequest(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final pos = _passengerLatLng(doc.data());
    if (pos != null) _mapController.move(pos, 15.5);
  }

  Future<void> _acceptRequest(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      await RideRequestService().acceptRequest(
        requestId: doc.id,
        driverId: widget.userData['uid'] ?? 'unknown_driver',
        driverName: widget.userData['name'] ?? 'Driver',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ride accepted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to accept: $e')),
      );
    }
  }

  void _setOnline(bool value) {
    setState(() => isOnline = value);
    if (value) {
      _startListeningForRequests();
    } else {
      _stopListeningForRequests();
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint("Location services are disabled.");
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint("Location permissions are denied.");
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint("Location permissions are permanently denied.");
        return;
      }

      // Fetch immediate current location
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      setState(() {
        _currentPosition = LatLng(position.latitude, position.longitude);
      });

      // Move camera to user's real coordinate
      _mapController.move(_currentPosition!, _defaultZoom);

      // Listen to location updates to keep the dot live
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((Position position) {
        if (!mounted) return;
        setState(() {
          _currentPosition = LatLng(position.latitude, position.longitude);
        });
      });
    } catch (e) {
      debugPrint("Error fetching location: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        // 1. Real Map using OpenStreetMap
        FlutterMap(
          mapController: _mapController,
          options: const MapOptions(
            initialCenter: _defaultPosition,
            initialZoom: _defaultZoom,
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
              subdomains: const ['0', '1', '2', '3'],
              userAgentPackageName: 'com.example.sawari',
              tileBuilder: isDark
                  ? (context, tileWidget, tile) {
                      return ColorFiltered(
                        colorFilter: const ColorFilter.matrix(<double>[
                          -0.90, 0, 0, 0, 230,
                          0, -0.90, 0, 0, 230,
                          0, 0, -0.90, 0, 230,
                          0, 0, 0, 1, 0,
                        ]),
                        child: tileWidget,
                      );
                    }
                  : null,
            ),
            if (_currentPosition != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _currentPosition!,
                    width: 36,
                    height: 36,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E88E5),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.blue.withValues(alpha: 0.4),
                                blurRadius: 6,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

            // Live passenger ride-request markers (only when online).
            if (isOnline && _activeRequests.isNotEmpty)
              MarkerLayer(
                markers: [
                  for (final doc in _activeRequests)
                    if (_passengerLatLng(doc.data()) != null)
                      Marker(
                        point: _passengerLatLng(doc.data())!,
                        width: 44,
                        height: 44,
                        child: GestureDetector(
                          onTap: () => _focusOnRequest(doc),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.25),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Colors.white, width: 2),
                                ),
                                child: const Icon(
                                  Icons.person,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
          ],
        ),

        // 2. Dim Overlay when Offline
        if (!isOnline)
          Positioned.fill(
            child: Container(
              color: isDark
                  ? Colors.black.withOpacity(0.6)
                  : Colors.white.withOpacity(0.5),
            ),
          ),

        // 3. Floating Menu Button
        Positioned(
          top: topPadding + 12,
          left: 16,
          child: Builder(
            builder: (context) {
              return FloatingActionButton(
                heroTag: 'driver_menu_btn',
                backgroundColor: theme.scaffoldBackgroundColor,
                elevation: 2,
                mini: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onPressed: () => Scaffold.of(context).openDrawer(),
                child: Icon(Icons.menu, color: theme.colorScheme.primary),
              );
            },
          ),
        ),

        // 4. Status Indicator (Top Center)
        Positioned(
          top: topPadding + 12,
          left: 80,
          right: 80,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: isOnline
                  ? const Color(0xFF10B981).withOpacity(0.9) // Emerald Green
                  : theme.scaffoldBackgroundColor.withOpacity(0.9),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Center(
              child: Text(
                isOnline ? 'You are Online' : 'You are Offline',
                style: TextStyle(
                  color: isOnline ? Colors.white : theme.colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),

        // 5. Center Map Pin (Only visible when online)
        if (isOnline)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 60.0),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.15),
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
                          color: theme.colorScheme.primary.withOpacity(0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

        // 6. Center "GO" Button (Visible when offline)
        if (!isOnline)
          Center(
            child: GestureDetector(
              onTap: () => _setOnline(true),
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary,
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withOpacity(0.4),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                  border: Border.all(
                    color: theme.colorScheme.primary.withOpacity(0.3),
                    width: 8,
                  ),
                ),
                child: const Center(
                  child: Text(
                    'GO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),

        // 7. Map Control Button (My Location)
        if (isOnline)
          Positioned(
            bottom: MediaQuery.of(context).size.height * 0.38,
            right: 16,
            child: Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.3 : 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FloatingActionButton(
                heroTag: 'driver_location_btn',
                backgroundColor: theme.scaffoldBackgroundColor,
                elevation: 0,
                mini: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onPressed: () {
                  if (_currentPosition != null) {
                    _mapController.move(_currentPosition!, _defaultZoom);
                  } else {
                    _mapController.move(_defaultPosition, _defaultZoom);
                  }
                },
                child: Icon(
                  Icons.my_location,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),

        // 8. Earnings Bottom Sheet
        _buildDriverBottomSheet(),
      ],
    );
  }

  Widget _buildDriverBottomSheet() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('rideRequests')
          .where('driverId', isEqualTo: widget.userData['uid'])
          .where('status', isEqualTo: 'matched')
          .snapshots(),
      builder: (context, matchSnap) {
        final matches = matchSnap.data?.docs ?? [];
        
        if (matches.isNotEmpty) {
          final matchDoc = matches.first;
          final matchData = matchDoc.data() as Map<String, dynamic>;
          final passengerId = matchData['passengerId'] ?? '';
          final passengerName = matchData['passengerName'] ?? 'Passenger';
          final passengerPhone = matchData['passengerPhone'] ?? '';
          final fare = matchData['fare'] ?? 0.0;
          final pickupAddress = matchData['pickup']?['address'] ?? 'Pickup';
          final destinationAddress = matchData['destination']?['address'] ?? 'Destination';
          
          return DraggableScrollableSheet(
            initialChildSize: 0.45,
            minChildSize: 0.25,
            maxChildSize: 0.7,
            snap: true,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  controller: scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 12, bottom: 20),
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[700] : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      
                      // Title
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Active Trip Matched',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      
                      // Passenger Info Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundImage: getProfileImageProvider(null, isDriver: false),
                                  backgroundColor: Colors.transparent,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        passengerName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        passengerPhone,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Rs. ${fare is num ? fare.toStringAsFixed(0) : fare.toString()}',
                                    style: const TextStyle(
                                      color: Color(0xFF10B981),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            
                            // Pickup
                            Row(
                              children: [
                                const Icon(Icons.my_location, size: 16, color: Color(0xFF10B981)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    pickupAddress,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            
                            // Destination
                            Row(
                              children: [
                                const Icon(Icons.location_on, size: 16, color: Colors.redAccent),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    destinationAddress,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: theme.colorScheme.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      
                      // Communication Options: Zego Call & Premium Chat
                      Row(
                        children: [
                          Expanded(
                            child: ZegoSendCallInvitationButton(
                              isVideoCall: false,
                              invitees: [
                                ZegoUIKitUser(
                                  id: passengerId,
                                  name: passengerName,
                                ),
                              ],
                              icon: ButtonIcon(
                                icon: const Icon(Icons.phone_in_talk, color: Colors.white, size: 16),
                                backgroundColor: const Color(0xFF10B981),
                              ),
                              iconSize: const Size(36, 36),
                              buttonSize: const Size(double.infinity, 48),
                              borderRadius: 14,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                final chatRoomId = 'chat_${passengerId}_${widget.userData['uid']}';
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      chatRoomId: chatRoomId,
                                      senderId: widget.userData['uid'] ?? '',
                                      senderName: widget.userData['name'] ?? 'Driver',
                                      receiverId: passengerId,
                                      receiverName: passengerName,
                                      isReceiverDriver: false,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.chat_bubble_outline, size: 18),
                              label: const Text(
                                'Chat',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      
                      // Complete Trip Action Button with Transaction updates
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () async {
                            try {
                              // 1. Mark request status as completed
                              await FirebaseFirestore.instance
                                  .collection('rideRequests')
                                  .doc(matchDoc.id)
                                  .update({
                                'status': 'completed',
                                'updatedAt': FieldValue.serverTimestamp(),
                              });
                              
                              // 2. Perform safe transaction to add earnings & trip counts to driver account
                              final driverDocRef = FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(widget.userData['uid']);
                              await FirebaseFirestore.instance.runTransaction((transaction) async {
                                final docSnap = await transaction.get(driverDocRef);
                                if (docSnap.exists) {
                                  final d = docSnap.data() as Map<String, dynamic>;
                                  final double curEarnings = d['earnings'] is num 
                                      ? (d['earnings'] as num).toDouble() 
                                      : 0.0;
                                  final double curTodayEarnings = d['todayEarnings'] is num 
                                      ? (d['todayEarnings'] as num).toDouble() 
                                      : 0.0;
                                  final int curTrips = d['totalTrips'] is int 
                                      ? d['totalTrips'] as int 
                                      : 0;
                                  final int curTodayTrips = d['todayTrips'] is int 
                                      ? d['todayTrips'] as int 
                                      : 0;
                                      
                                  transaction.update(driverDocRef, {
                                    'earnings': curEarnings + fare,
                                    'todayEarnings': curTodayEarnings + fare,
                                    'totalTrips': curTrips + 1,
                                    'todayTrips': curTodayTrips + 1,
                                  });
                                }
                              });
                              
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Trip completed successfully! Keep up the good work.'),
                                    backgroundColor: Color(0xFF10B981),
                                  ),
                                );
                              }
                            } catch (e) {
                              debugPrint("Error completing trip transaction: $e");
                            }
                          },
                          icon: const Icon(Icons.check, size: 20),
                          label: const Text(
                            'Complete Trip',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              );
            },
          );
        }

        // Return default scrollable sheet if no active trip matches!
        return DraggableScrollableSheet(
          initialChildSize: 0.35,
          minChildSize: 0.15,
          maxChildSize: 0.6,
          snap: true,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.4 : 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                controller: scrollController,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag Handle
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 24),
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.grey[700]
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),

                    // Offline/Online Toggle Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withOpacity(0.05)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withOpacity(0.05)
                              : const Color(0xFFF1F5F9),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Accepting Rides',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isOnline
                                    ? 'You are visible to passengers'
                                    : 'Go online to start earning',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          Switch(
                            value: isOnline,
                            activeThumbColor: const Color(0xFF10B981),
                            onChanged: _setOnline,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Incoming live ride requests (only when online)
                    if (isOnline) _buildIncomingRequestsSection(theme, isDark),

                    // Today's Summary
                    Text(
                      'Today\'s Summary',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),

                    StreamBuilder<DocumentSnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('users')
                          .doc(widget.userData['uid'])
                          .snapshots(),
                      builder: (context, snapshot) {
                        Map<String, dynamic> data = widget.userData;
                        if (snapshot.hasData && snapshot.data!.exists) {
                          data = snapshot.data!.data() as Map<String, dynamic>;
                        }

                        final earningsVal = data['todayEarnings'] ?? data['earnings'] ?? 0.0;
                        final earningsStr = earningsVal is num
                            ? 'Rs. ${earningsVal.toStringAsFixed(0)}'
                            : earningsVal.toString();

                        final tripsVal = data['todayTrips'] ?? data['totalTrips'] ?? 0;
                        final tripsStr = tripsVal.toString();

                        final hoursVal = data['onlineHours'] ?? 0.0;
                        final hoursStr = hoursVal is num
                            ? '${hoursVal.toStringAsFixed(1)}h'
                            : hoursVal.toString();

                        final acceptVal = data['acceptanceRate'] ?? 100.0;
                        final acceptStr = acceptVal is num
                            ? '${acceptVal.toStringAsFixed(0)}%'
                            : acceptVal.toString();

                        return Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _buildSummaryCard(
                                    'Earnings',
                                    earningsStr,
                                    Icons.attach_money,
                                    const Color(0xFF10B981),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _buildSummaryCard(
                                    'Trips',
                                    tripsStr,
                                    Icons.route_outlined,
                                    theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildSummaryCard(
                                    'Time Online',
                                    hoursStr,
                                    Icons.access_time,
                                    const Color(0xFFF59E0B),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _buildSummaryCard(
                                    'Acceptance',
                                    acceptStr,
                                    Icons.check_circle_outline,
                                    const Color(0xFF6366F1),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSummaryCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.05)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomingRequestsSection(ThemeData theme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.notifications_active, color: Color(0xFF10B981)),
            const SizedBox(width: 8),
            Text(
              'Live Ride Requests',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_activeRequests.length}',
                style: const TextStyle(
                  color: Color(0xFF10B981),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_activeRequests.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color:
                  isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.06)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Text(
              'Waiting for passengers to request a ride...',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          )
        else
          Column(
            children: [
              for (final doc in _activeRequests)
                _buildRequestCard(doc, theme, isDark),
            ],
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildRequestCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    ThemeData theme,
    bool isDark,
  ) {
    final data = doc.data();
    final name = data['passengerName'] ?? 'Passenger';
    final pickupAddr = (data['pickup'] is Map)
        ? (data['pickup']['address'] ?? '') as String
        : '';
    final destAddr = (data['destination'] is Map)
        ? (data['destination']['address'] ?? '') as String
        : '';
    final fareVal = data['fare'];
    final fareStr = fareVal is num ? 'Rs. ${fareVal.toStringAsFixed(0)}' : '';
    final vehicle = data['vehicleType'] ?? '';

    final passengerPos = _passengerLatLng(data);
    String distanceStr = '';
    if (passengerPos != null && _currentPosition != null) {
      final meters = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        passengerPos.latitude,
        passengerPos.longitude,
      );
      distanceStr = meters < 1000
          ? '${meters.toStringAsFixed(0)} m away'
          : '${(meters / 1000).toStringAsFixed(1)} km away';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF10B981).withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor:
                    const Color(0xFF10B981).withOpacity(0.15),
                child: const Icon(Icons.person,
                    color: Color(0xFF10B981), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (distanceStr.isNotEmpty)
                      Text(
                        distanceStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                  ],
                ),
              ),
              if (fareStr.isNotEmpty)
                Text(
                  fareStr,
                  style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (pickupAddr.isNotEmpty)
            Row(
              children: [
                const Icon(Icons.my_location,
                    size: 14, color: Color(0xFF10B981)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    pickupAddr,
                    style: TextStyle(
                        fontSize: 12, color: theme.colorScheme.onSurface),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          if (destAddr.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.location_on,
                    size: 14, color: Colors.redAccent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    destAddr,
                    style: TextStyle(
                        fontSize: 12, color: theme.colorScheme.onSurface),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (vehicle.toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Vehicle: $vehicle',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _focusOnRequest(doc),
                  icon: const Icon(Icons.location_searching, size: 16),
                  label: const Text('View'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _acceptRequest(doc),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
