import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

/// One possible mood returned by a trained model.
class MoodAlternative {
  const MoodAlternative({
    required this.mood,
    required this.confidence,
  });

  final String mood;
  final double confidence;
}

/// The result returned after classifying an image.
class MoodPrediction {
  const MoodPrediction({
    required this.mood,
    required this.confidence,
    required this.modelType,
    required this.alternatives,
  });

  /// The highest-scoring mood.
  final String mood;

  /// The model's score for [mood], from 0.0 to 1.0.
  final double confidence;

  /// Either "Selfie" or "General image".
  final String modelType;

  /// The highest-scoring moods in descending order.
  final List<MoodAlternative> alternatives;
}

/// Loads and runs the selfie and general-image TensorFlow Lite models.
class MoodImageClassifier {
  static const int _imageSize = 224;

  static const List<String> _fallbackLabels = [
    'Hopeful',
    'Gloomy',
    'Happy',
    'Melancholy',
    'Calm',
    'Excited',
  ];

  late final Interpreter _selfieInterpreter;
  late final Interpreter _posterInterpreter;

  late final List<String> _selfieLabels;
  late final List<String> _posterLabels;

  /// Detects whether the uploaded image contains a face.
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.1,
    ),
  );

  /// Loads both models and their label files from Flutter assets.
  Future<void> load() async {
    _selfieInterpreter = await Interpreter.fromAsset(
      'assets/models/selfie_mood.tflite',
    );

    _posterInterpreter = await Interpreter.fromAsset(
      'assets/models/poster_mood.tflite',
    );

    _selfieLabels = await _loadLabels(
      'assets/models/selfie_mood_labels.txt',
    );

    _posterLabels = await _loadLabels(
      'assets/models/poster_mood_labels.txt',
    );
  }

  /// Reads one label per line from a model's labels file.
  Future<List<String>> _loadLabels(String assetPath) async {
    final contents = await rootBundle.loadString(assetPath);

    final labels = contents
        .split('\n')
        .map((label) => label.trim())
        .where((label) => label.isNotEmpty)
        .toList();

    return labels.isEmpty ? _fallbackLabels : labels;
  }

  /// Classifies an image using the selfie or general-image model.
  ///
  /// A sufficiently large face is routed to the selfie model. Otherwise,
  /// the complete image is routed to the poster/general-image model.
  Future<MoodPrediction> classify(XFile file) async {
    final imageBytes = await file.readAsBytes();
    final decodedImage = img.decodeImage(imageBytes);

    if (decodedImage == null) {
      throw Exception('The selected image could not be decoded.');
    }

    final faces = await _faceDetector.processImage(
      InputImage.fromFilePath(file.path),
    );

    Face? largestFace;

    if (faces.isNotEmpty) {
      largestFace = faces.reduce(
        (first, second) {
          final firstArea =
              first.boundingBox.width * first.boundingBox.height;

          final secondArea =
              second.boundingBox.width * second.boundingBox.height;

          return firstArea >= secondArea ? first : second;
        },
      );
    }

    var useSelfieModel = false;
    img.Image imageForClassification = decodedImage;

    if (largestFace != null) {
      final faceArea =
          largestFace.boundingBox.width *
          largestFace.boundingBox.height;

      final completeImageArea =
          decodedImage.width * decodedImage.height;

      final faceRatio = faceArea / completeImageArea;

      // A face covering at least 15% of the image is treated as a selfie.
      if (faceRatio >= 0.15) {
        useSelfieModel = true;

        // The selfie model was trained on face-centered images, so crop the
        // detected face before running the model.
        imageForClassification = _cropFace(
          decodedImage,
          largestFace.boundingBox,
        );
      }
    }

    if (useSelfieModel) {
      return _runModel(
        interpreter: _selfieInterpreter,
        labels: _selfieLabels,
        image: imageForClassification,
        modelType: 'Selfie',
      );
    }

    return _runModel(
      interpreter: _posterInterpreter,
      labels: _posterLabels,
      image: imageForClassification,
      modelType: 'General image',
    );
  }

  /// Crops the detected face while keeping the crop inside the image bounds.
  img.Image _cropFace(
    img.Image original,
    dynamic boundingBox,
  ) {
    final left = boundingBox.left
        .floor()
        .clamp(0, original.width - 1)
        .toInt();

    final top = boundingBox.top
        .floor()
        .clamp(0, original.height - 1)
        .toInt();

    final right = boundingBox.right
        .ceil()
        .clamp(left + 1, original.width)
        .toInt();

    final bottom = boundingBox.bottom
        .ceil()
        .clamp(top + 1, original.height)
        .toInt();

    return img.copyCrop(
      original,
      x: left,
      y: top,
      width: right - left,
      height: bottom - top,
    );
  }

  /// Resizes the image, runs the TensorFlow Lite model, and ranks the moods.
  Future<MoodPrediction> _runModel({
    required Interpreter interpreter,
    required List<String> labels,
    required img.Image image,
    required String modelType,
  }) async {
    final resized = img.copyResize(
      image,
      width: _imageSize,
      height: _imageSize,
    );

    // The training scripts used MobileNetV3 with include_preprocessing=True.
    // Therefore, the model expects RGB values in the 0-255 range here.
    final input = [
      List.generate(
        _imageSize,
        (y) => List.generate(
          _imageSize,
          (x) {
            final pixel = resized.getPixel(x, y);

            return [
              pixel.r.toDouble(),
              pixel.g.toDouble(),
              pixel.b.toDouble(),
            ];
          },
        ),
      ),
    ];

    final output = [
      List<double>.filled(labels.length, 0.0),
    ];

    interpreter.run(input, output);

    final scores = output[0];

    final rankedIndexes = List<int>.generate(
      scores.length,
      (index) => index,
    )..sort(
        (first, second) =>
            scores[second].compareTo(scores[first]),
      );

    final alternatives = rankedIndexes
        .take(3)
        .map(
          (index) => MoodAlternative(
            mood: labels[index],
            confidence: scores[index],
          ),
        )
        .toList();

    final best = alternatives.first;

    return MoodPrediction(
      mood: best.mood,
      confidence: best.confidence,
      modelType: modelType,
      alternatives: alternatives,
    );
  }

  /// Releases native model and face-detector resources.
  void dispose() {
    _selfieInterpreter.close();
    _posterInterpreter.close();
    _faceDetector.close();
  }
}