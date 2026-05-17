import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Service responsible for managing live ride requests and broadcasting
/// the passenger's live location to listening drivers.
class RideRequestService {
  static final RideRequestService _instance = RideRequestService._internal();
  factory RideRequestService() => _instance;
  RideRequestService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  StreamSubscription<Position>? _locationSub;
  String? _activeRequestId;

  String? get activeRequestId => _activeRequestId;

  /// Creates a new ride request document and starts streaming the
  /// passenger's live GPS location into that document.
  Future<String> startRideRequest({
    required String passengerId,
    required String passengerName,
    String? passengerPhone,
    required LatLng pickup,
    required String pickupAddress,
    required LatLng destination,
    required String destinationAddress,
    required String vehicleType,
    required double fare,
  }) async {
    // If an old request is still active, cancel it before starting a new one.
    await cancelActiveRequest();

    final docRef = _firestore.collection('rideRequests').doc();
    _activeRequestId = docRef.id;

    await docRef.set({
      'passengerId': passengerId,
      'passengerName': passengerName,
      'passengerPhone': passengerPhone,
      'pickup': {
        'lat': pickup.latitude,
        'lng': pickup.longitude,
        'address': pickupAddress,
      },
      'destination': {
        'lat': destination.latitude,
        'lng': destination.longitude,
        'address': destinationAddress,
      },
      'liveLocation': {
        'lat': pickup.latitude,
        'lng': pickup.longitude,
      },
      'vehicleType': vehicleType,
      'fare': fare,
      'status': 'searching',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // Start streaming live GPS updates to the document.
    try {
      _locationSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((Position pos) {
        if (_activeRequestId == null) return;
        _firestore.collection('rideRequests').doc(_activeRequestId).update({
          'liveLocation': {
            'lat': pos.latitude,
            'lng': pos.longitude,
          },
          'updatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      });
    } catch (_) {
      // Live updates are best-effort; the doc still has the initial location.
    }

    return docRef.id;
  }

  /// Marks the active ride request as matched (a driver accepted).
  Future<void> markMatched({String? driverId, String? driverName}) async {
    final id = _activeRequestId;
    if (id == null) return;
    await _firestore.collection('rideRequests').doc(id).update({
      'status': 'matched',
      if (driverId != null) 'driverId': driverId,
      if (driverName != null) 'driverName': driverName,
      'updatedAt': FieldValue.serverTimestamp(),
    }).catchError((_) {});
    await _locationSub?.cancel();
    _locationSub = null;
  }

  /// Cancels the active ride request (passenger backed out / closed app).
  Future<void> cancelActiveRequest() async {
    final id = _activeRequestId;
    await _locationSub?.cancel();
    _locationSub = null;
    _activeRequestId = null;
    if (id == null) return;
    try {
      await _firestore.collection('rideRequests').doc(id).update({
        'status': 'cancelled',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // ignore
    }
  }

  /// Stream of all currently active (searching) ride requests for drivers.
  Stream<QuerySnapshot<Map<String, dynamic>>> activeRequestsStream() {
    return _firestore
        .collection('rideRequests')
        .where('status', isEqualTo: 'searching')
        .snapshots();
  }

  /// Accept a ride request as a driver.
  Future<void> acceptRequest({
    required String requestId,
    required String driverId,
    required String driverName,
  }) async {
    await _firestore.collection('rideRequests').doc(requestId).update({
      'status': 'matched',
      'driverId': driverId,
      'driverName': driverName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
