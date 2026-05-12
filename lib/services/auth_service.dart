import 'dart:io';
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
      UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      String uid = userCredential.user!.uid;

      // 2. Send Verification Email
      await userCredential.user!.sendEmailVerification();

      String? photoUrl;
      // 3. Upload Profile Photo if exists
      if (profileImage != null) {
        try {
          Reference ref = _storage.ref().child('profile_images').child('$uid.jpg');
          UploadTask uploadTask = ref.putFile(profileImage);
          TaskSnapshot snapshot = await uploadTask.timeout(const Duration(seconds: 10));
          photoUrl = await snapshot.ref.getDownloadURL();
        } catch (e) {
          print("Failed to upload profile image: $e");
          // Proceed without photoUrl if upload fails
        }
      }

      // 4. Save to Firestore
      userData['email'] = email;
      userData['photoUrl'] = photoUrl;
      userData['createdAt'] = FieldValue.serverTimestamp();
      userData['uid'] = uid;

      await _firestore.collection('users').doc(uid).set(userData).timeout(const Duration(seconds: 10));

      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }
}
