import 'dart:io';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  // Sign In using Email
  Future<UserCredential?> signInWithEmail(String email, String password) async {
    try {
      UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Check if email is verified
      if (userCredential.user != null && !userCredential.user!.emailVerified) {
        throw FirebaseAuthException(
          code: 'email-not-verified',
          message: 'Please verify your email before logging in.',
        );
      }

      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  // Sign Up using Email, Upload Image, Save Profile, and Send Verification Email
  Future<UserCredential?> signUpWithEmail({
    required String email,
    required String password,
    required Map<String, dynamic> userData, // Contains name, phone, role, etc.
    File? profileImage,
  }) async {
    try {
      // 1. Create User with Email and Password
      UserCredential userCredential = await _auth
          .createUserWithEmailAndPassword(email: email, password: password);

      String uid = userCredential.user!.uid;

      // 2. Send Verification Email
      await userCredential.user!.sendEmailVerification();

      String? photoUrl;
      // 3. Convert Profile Photo to Base64 if exists
      if (profileImage != null) {
        try {
          List<int> imageBytes = await profileImage.readAsBytes();
          photoUrl = base64Encode(imageBytes);
        } catch (e) {
          print("Failed to convert profile image to base64: $e");
          // Proceed without photoUrl if conversion fails
        }
      }

      // 4. Save to Firestore
      userData['email'] = email;
      userData['photoUrl'] = photoUrl;
      userData['createdAt'] = FieldValue.serverTimestamp();
      userData['uid'] = uid;

      await _firestore
          .collection('users')
          .doc(uid)
          .set(userData)
          .timeout(const Duration(seconds: 10));

      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  // Send Password Reset Email
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }
}
