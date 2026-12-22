import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class CloudinaryService {
  // Step 1-la neenga edutha Cloud Name & Preset inga podunga
  static const String cloudName = 'g6qdu6qf';
  static const String uploadPreset = 'catalog_upload';

  final ImagePicker _picker = ImagePicker();

  // Public helper: Upload raw image bytes to Cloudinary and return HTTPS secure_url
  Future<String?> uploadBytes(Uint8List imageBytes, String fileName) =>
      _uploadToCloudinary(imageBytes, fileName);

  // Internal helper: Bytes-a Cloudinary-ku anuppi URL vaangum
  Future<String?> _uploadToCloudinary(
    Uint8List imageBytes,
    String fileName,
  ) async {
    try {
      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            imageBytes,
            filename: fileName,
          ),
        );

      final response = await request.send();

      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final jsonMap = jsonDecode(responseData) as Map<String, dynamic>;
        return jsonMap['secure_url'] as String?; // HTTPS Image URL
      } else {
        debugPrint('Cloudinary Upload Failed: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      debugPrint('Cloudinary Error: $e');
      return null;
    }
  }

  // 1. PRODUCT-KU 2 TO 3 IMAGES UPLOAD PANRA FUNCTION
  Future<List<String>> uploadProductImages({int maxImages = 3}) async {
    final List<String> imageUrls = [];

    // Gallery-la irundhu multiple images select panna
    final List<XFile> pickedFiles = await _picker.pickMultiImage(
      imageQuality: 75, // Storage save panna 75% quality
      maxWidth: 1080,
    );

    if (pickedFiles.isEmpty) return imageUrls;

    // Max 3 images mattum eduthu ovvonna upload pannum
    for (final file in pickedFiles.take(maxImages)) {
      final Uint8List bytes = await file.readAsBytes();
      final String? url = await _uploadToCloudinary(bytes, file.name);
      if (url != null) {
        imageUrls.add(url);
      }
    }

    return imageUrls; // ['url1', 'url2', 'url3'] return aagum
  }

  // 2. OFFER BANNER-KU 1 IMAGE UPLOAD PANRA FUNCTION
  Future<String?> uploadBannerImage() async {
    final XFile? pickedFile = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80, // Banner nalla clarity-a irukka 80%
      maxWidth: 1280,
    );

    if (pickedFile == null) return null;

    final Uint8List bytes = await pickedFile.readAsBytes();
    return _uploadToCloudinary(bytes, pickedFile.name);
  }
}
