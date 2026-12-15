import 'package:firebase_core/firebase_core.dart';

// Fill these 5 values from Firebase console > Project settings > your Android app > google-services.json.
// Or replace this whole file by running `flutterfire configure`.
class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
    apiKey: 'AIzaSyBamWhjwd6JIfZX4hjPcvdRKXBhwWoNRQU', // client > api_key > current_key
    appId: '1:1096682100437:android:4b6e51cd9442a409b2f45c',, // client > client_info > mobilesdk_app_id
    messagingSenderId: '1096682100437', // project_info > project_number
    projectId: 'chodumart-fbe83', // project_info > project_id
    storageBucket: 'chodumart-fbe83.firebasestorage.app', // project_info > storage_bucket
  );
}
