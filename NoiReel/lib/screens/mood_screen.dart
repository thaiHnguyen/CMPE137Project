import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../services/mood_image_classifier.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/mood_row.dart';
import 'mood_text_matcher.dart';
import 'mood_titles_screen.dart';
import 'title_details_screen.dart';

/// Displays the available moods and provides voice/image mood detection.
class MoodScreen extends StatefulWidget {
  const MoodScreen({
    super.key,
    required this.api,
  });

  final ApiClient api;

  @override
  State<MoodScreen> createState() => _MoodScreenState();
}

class _MoodScreenState extends State<MoodScreen> {
  late Future<List<Mood>> _moods = widget.api.getMoods();

  // Handles Android speech recognition.
  final SpeechToText _speech = SpeechToText();

  // Opens the Android camera or gallery.
  final ImagePicker _imagePicker = ImagePicker();

  // Loads and runs the two TensorFlow Lite models.
  MoodImageClassifier? _imageClassifier;

  // Stores the image-model loading error, if one occurs.
  String? _imageClassifierError;

  // Prevents repeated image selections during classification.
  bool _classifyingImage = false;

  // Tracks speech-recognition availability.
  bool _speechReady = false;

  // Tracks whether the microphone is listening.
  bool _isListening = false;

  // Displays the words recognized by Android.
  String _recognizedText = '';

  // Forces mood rows to reload.
  int _reloads = 0;

  // Stores only the privacy-warning preference, never an image.
  static const String _selfieWarningPreferenceKey =
      'hide_selfie_privacy_warning';

  @override
  void initState() {
    super.initState();

    _initializeSpeech();
    _initializeImageClassifier();
  }

  /// Initializes the local TensorFlow Lite image models.
  Future<void> _initializeImageClassifier() async {
    final classifier = MoodImageClassifier();

    try {
      await classifier.load();

      if (!mounted) {
        classifier.dispose();
        return;
      }

      setState(() {
        _imageClassifier = classifier;
        _imageClassifierError = null;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not load image models: $error');
      debugPrint('$stackTrace');

      if (!mounted) return;

      setState(() {
        _imageClassifierError = error.toString();
      });
    }
  }

  /// Shows the privacy notice before opening the camera.
  Future<bool> _confirmSelfieProcessing() async {
    final preferences = await SharedPreferences.getInstance();

    // Skip the warning if the user previously selected this option.
    final hideWarning = preferences.getBool(
          _selfieWarningPreferenceKey,
        ) ??
        false;

    if (hideWarning) {
      return true;
    }

    bool doNotShowAgain = false;

    final shouldProceed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.privacy_tip_outlined),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Selfie privacy notice'),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your selfie will be processed locally on '
                      'this device to estimate a mood.',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'NoiReel does not upload or sell your image '
                      'to third parties. The temporary camera file '
                      'will be deleted after processing is complete.',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'The app does not delete original images '
                      'from your personal gallery.',
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity:
                          ListTileControlAffinity.leading,
                      value: doNotShowAgain,
                      title: const Text(
                        'Do not show this message again',
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          doNotShowAgain = value ?? false;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context, false);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(context, true);
                  },
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );

    // Saves only the checkbox preference.
    if (shouldProceed == true && doNotShowAgain) {
      await preferences.setBool(
        _selfieWarningPreferenceKey,
        true,
      );
    }

    return shouldProceed == true;
  }

  /// Displays the camera/gallery selection menu.
  Future<void> _showImageSourceChooser() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take a selfie'),
                onTap: () {
                  Navigator.pop(context, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.pop(context, ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );

    if (source == null) return;

    // The privacy notice is required only for camera selfies.
    if (source == ImageSource.camera) {
      final shouldProceed = await _confirmSelfieProcessing();

      if (!shouldProceed) return;
    }

    await _pickAndClassifyImage(source);
  }

  /// Selects an image and sends it to the appropriate CNN.
  Future<void> _pickAndClassifyImage(
    ImageSource source,
  ) async {
    final classifier = _imageClassifier;

    if (classifier == null) {
      _showMessage(
        _imageClassifierError ??
            'The image classifier is still loading.',
      );
      return;
    }

    XFile? selectedFile;

    try {
      selectedFile = await _imagePicker.pickImage(
        source: source,
      );

      // The user cancelled the camera or gallery.
      if (selectedFile == null) return;

      if (mounted) {
        setState(() {
          _classifyingImage = true;
        });
      }

      // Runs the local selfie or general-image model.
      final prediction = await classifier.classify(
        selectedFile,
      );

      await _showImagePrediction(prediction);
    } catch (error) {
      _showMessage(
        'Could not classify the image: $error',
      );
    } finally {
      // Delete only the temporary camera file.
      //
      // Do not delete gallery files because they belong to the user.
      if (source == ImageSource.camera &&
          selectedFile != null) {
        try {
          await File(selectedFile.path).delete();
        } catch (error) {
          debugPrint(
            'Could not delete temporary selfie file: $error',
          );
        }
      }

      if (mounted) {
        setState(() {
          _classifyingImage = false;
        });
      }
    }
  }

  /// Opens the mood page selected by the image classifier.
  Future<void> _showImagePrediction(
    MoodPrediction prediction,
  ) async {
    final moods = await _moods;

    Mood? matchedMood;

    for (final mood in moods) {
      if (mood.name.toLowerCase() ==
          prediction.mood.toLowerCase()) {
        matchedMood = mood;
        break;
      }
    }

    if (!mounted) return;

    if (matchedMood == null) {
      _showMessage(
        'Detected "${prediction.mood}", '
        'but that mood was not found.',
      );
      return;
    }

    _showMessage(
      'Closest mood detected: ${matchedMood.name}',
    );

    _openMood(matchedMood);
  }

  /// Initializes Android speech recognition.
  Future<void> _initializeSpeech() async {
    final available = await _speech.initialize();

    if (!mounted) return;

    setState(() {
      _speechReady = available;
    });
  }

  /// Starts listening for a spoken mood.
  Future<void> _startListening() async {
    if (!_speechReady) {
      _showMessage(
        'Speech recognition is unavailable or microphone '
        'permission was denied.',
      );
      return;
    }

    setState(() {
      _isListening = true;
      _recognizedText = '';
    });

    await _speech.listen(
      onResult: _onSpeechResult,
    );
  }

  /// Stops speech recognition.
  Future<void> _stopListening() async {
    await _speech.stop();

    if (!mounted) return;

    setState(() {
      _isListening = false;
    });
  }

  /// Receives speech-recognition results from Android.
  void _onSpeechResult(
    SpeechRecognitionResult result,
  ) {
    if (!mounted) return;

    setState(() {
      _recognizedText = result.recognizedWords;
    });

    if (result.finalResult) {
      _processFinalSpeech(result.recognizedWords);
    }
  }

  /// Converts spoken words into a mood and opens its movie page.
  Future<void> _processFinalSpeech(
    String spokenPhrase,
  ) async {
    await _speech.stop();

    if (!mounted) return;

    setState(() {
      _isListening = false;
    });

    final moodName = MoodTextMatcher.match(
      spokenPhrase,
    );

    if (moodName == null) {
      _showMessage(
        'No mood detected. Try saying “I feel calm.”',
      );
      return;
    }

    final moods = await _moods;

    Mood? matchedMood;

    for (final mood in moods) {
      if (mood.name.toLowerCase() ==
          moodName.toLowerCase()) {
        matchedMood = mood;
        break;
      }
    }

    if (!mounted) return;

    if (matchedMood == null) {
      _showMessage(
        'Mood "$moodName" was not found.',
      );
      return;
    }

    _showMessage(
      'Mood detected: ${matchedMood.name}',
    );

    _openMood(matchedMood);
  }

  /// Displays a message at the bottom of the screen.
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }

  /// Reloads the mood list.
  Future<void> _reload() async {
    final moods = widget.api.getMoods();

    setState(() {
      _moods = moods;
      _reloads++;
    });

    try {
      await moods;
    } catch (_) {
      // FutureBuilder displays the error message.
    }
  }

  /// Opens a movie details page.
  void _open(TitleCard title) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) {
          return TitleDetailsScreen(
            api: widget.api,
            title: title,
          );
        },
      ),
    );
  }

  /// Opens the movie list for a mood.
  void _openMood(Mood mood) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) {
          return MoodTitlesScreen(
            api: widget.api,
            mood: mood,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _speech.cancel();
    _imageClassifier?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('NOIREEL'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<Mood>>(
          future: _moods,
          builder: (context, snapshot) {
            final loading =
                snapshot.connectionState !=
                    ConnectionState.done;

            final moods =
                snapshot.data ?? const <Mood>[];

            return ListView(
              padding: const EdgeInsets.only(
                bottom: 140,
              ),
              children: [
                FadeSlideIn(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      20,
                      16,
                      0,
                    ),
                    child: Text(
                      'Browse by mood',
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),

                // Displays the recognized phrase.
                if (_recognizedText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      0,
                    ),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          _isListening
                              ? Icons.mic
                              : Icons.record_voice_over,
                        ),
                        title: Text(
                          _isListening
                              ? 'Listening...'
                              : 'You said: $_recognizedText',
                        ),
                        subtitle: const Text(
                          'Try saying “I feel down” or '
                          '“I feel calm.”',
                        ),
                      ),
                    ),
                  ),

                if (loading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (snapshot.hasError)
                  FadeSlideIn(
                    child: _Notice(
                      text: '${snapshot.error}',
                      onRetry: _reload,
                    ),
                  )
                else if (moods.isEmpty)
                  const FadeSlideIn(
                    child: _Notice(
                      text: 'No moods yet. '
                          'Run db/seed_moods.sql on the server.',
                    ),
                  )
                else
                  for (final (index, mood) in moods.indexed)
                    FadeSlideIn.staggered(
                      key: ValueKey(
                        '${mood.id}-$_reloads',
                      ),
                      index: index + 1,
                      step: const Duration(
                        milliseconds: 90,
                      ),
                      child: MoodRow(
                        mood: mood,
                        api: widget.api,
                        onTitleTap: _open,
                        onOpen: () => _openMood(mood),
                      ),
                    ),
              ],
            );
          },
        ),
      ),

      // These buttons remain fixed while the mood list scrolls.
      floatingActionButtonLocation:
          FloatingActionButtonLocation.centerFloat,

      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Starts or stops voice mood detection.
          FloatingActionButton.large(
            heroTag: 'voiceMoodButton',
            tooltip: _isListening
                ? 'Stop listening'
                : 'Describe your mood',
            onPressed: _isListening
                ? _stopListening
                : _startListening,
            child: Icon(
              _isListening
                  ? Icons.mic
                  : Icons.mic_none,
            ),
          ),

          const SizedBox(width: 24),

          // Opens the camera/gallery selection menu.
          FloatingActionButton.large(
            heroTag: 'imageMoodButton',
            tooltip: 'Choose an image',
            onPressed: _classifyingImage
                ? null
                : _showImageSourceChooser,
            child: _classifyingImage
                ? const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                    ),
                  )
                : const Icon(Icons.image),
          ),
        ],
      ),
    );
  }
}

/// Displays an error or empty-state message.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    this.onRetry,
  });

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }
}