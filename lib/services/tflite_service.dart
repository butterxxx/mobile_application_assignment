import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_litert/flutter_litert.dart';
import 'package:image/image.dart' as img;

class PredictionResult {
  final String label;
  final double confidence;

  PredictionResult({
    required this.label,
    required this.confidence,
  });
}

class TfliteService {
  Interpreter? _interpreter;
  List<String> _labels = [];

  bool get isReady => _interpreter != null && _labels.isNotEmpty;

  Future<void> loadModel({
    required String modelAssetPath,
    required String labelsAssetPath,
  }) async {
    _interpreter = await Interpreter.fromAsset(modelAssetPath);

    final rawLabels = await rootBundle.loadString(labelsAssetPath);
    _labels = rawLabels
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    print('Model loaded successfully');
    print('Labels count: ${_labels.length}');
    print('Input shape: ${_interpreter?.getInputTensor(0).shape}');
    print('Input type: ${_interpreter?.getInputTensor(0).type}');
    print('Output shape: ${_interpreter?.getOutputTensor(0).shape}');
    print('Output type: ${_interpreter?.getOutputTensor(0).type}');
  }

  Future<PredictionResult?> runModelOnImage(String imagePath) async {
    if (_interpreter == null || _labels.isEmpty) return null;

    try {
      final imageBytes = await File(imagePath).readAsBytes();
      final decodedImage = img.decodeImage(imageBytes);

      if (decodedImage == null) return null;

      final resized = img.copyResize(decodedImage, width: 224, height: 224);

      final input = List.generate(
        1,
            (_) => List.generate(
          224,
              (y) => List.generate(
            224,
                (x) {
              final pixel = resized.getPixel(x, y);
              return [
                pixel.r / 255.0,
                pixel.g / 255.0,
                pixel.b / 255.0,
              ];
            },
          ),
        ),
      );

      final output = [List<double>.filled(_labels.length, 0.0)];

      _interpreter!.run(input, output);

      final scores = output[0];
      int bestIndex = 0;
      double bestScore = scores[0];

      for (int i = 1; i < scores.length; i++) {
        if (scores[i] > bestScore) {
          bestScore = scores[i];
          bestIndex = i;
        }
      }

      print('Predicted label: ${_labels[bestIndex]}');
      print('Confidence: $bestScore');

      return PredictionResult(
        label: _labels[bestIndex],
        confidence: bestScore,
      );
    } catch (e) {
      print('Inference failed: $e');
      return null;
    }
  }

  void dispose() {
    _interpreter?.close();
  }
}