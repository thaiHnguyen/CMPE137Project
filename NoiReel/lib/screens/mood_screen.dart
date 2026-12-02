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

  // The models loading, so two taps don't load them twice.
  Future<MoodImageClassifier>? _imageClassifierLoading;

  // Prevents repeated image selections during classification.
  bool _classifyingImage = false;

  // Speech availability: null until the first mic tap.
  bool? _speechReady;

  // Tracks whether the microphone is listening.
  bool _isListening = false;

  // Displays the words recognized by Android.
  String _recognizedText = '';

  // Forces mood rows to reload.
  int _reloads = 0;

  // Stores only the privacy-warning preference, never an image.
  static const String _selfieWarningPreferenceKey =
      'hide_selfie_privacy_warning';

  // Speech and the image models start on first use, not here. The tabs
  // are all built when the app opens, so loading two 3.7 MB models and
  // the speech service in initState slowed down every launch (and asked
  // for the microphone before anyone tapped the mic).

  /// Loads the two TensorFlow Lite models the first time an image is
  /// picked, then reuses them. Throws if they can't be loaded; the next
  /// try loads them again.
  Future<MoodImageClassifier> _loadImageClassifier() {
    final loaded = _imageClassifier;
    if (loaded != null) return Future.value(loaded);

    return _imageClassifierLoading ??= () async {
      final classifier = MoodImageClassifier();
      try {
        await classifier.load();
        _imageClassifier = classifier;
        return classifier;
      } catch (error, stackTrace) {
        debugPrint('Could not load image models: $error');
        debugPrint('$stackTrace');
        _imageClassifierLoading = null; // Try again next time
        rethrow;
      }
    }();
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

    if (!mounted) return false;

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
    // Start loading the models while the camera or gallery is open.
    // Errors are handled when the result is needed, below.
    final loading = _loadImageClassifier();
    loading.ignore();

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

      final MoodImageClassifier classifier;
      try {
        classifier = await loading;
      } catch (_) {
        _showMessage("Couldn't load the image mood models. Try again.");
        return;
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

  /// Starts speech recognition once, on the first mic tap. False if it's
  /// missing or the microphone permission was denied.
  Future<bool> _initializeSpeech() async {
    final ready = _speechReady;
    if (ready != null) return ready;

    bool available;
    try {
      available = await _speech.initialize(
        onStatus: (status) {
          // Listening also ends on its own after a pause.
          if ((status == SpeechToText.doneStatus ||
                  status == SpeechToText.notListeningStatus) &&
              mounted &&
              _isListening) {
            setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted && _isListening) {
            setState(() => _isListening = false);
          }
        },
      );
    } catch (error) {
      debugPrint('Could not start speech recognition: $error');
      available = false;
    }
    _speechReady = available;
    return available;
  }

  /// Starts listening for a spoken mood.
  Future<void> _startListening() async {
    if (!await _initializeSpeech()) {
      _showMessage(
        'Speech recognition is unavailable or microphone '
        'permission was denied.',
      );
      return;
    }
    if (!mounted) return;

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
    if (_speechReady == true) _speech.cancel();
    // Also frees models that finish loading after the page is gone.
    _imageClassifierLoading?.then(
      (classifier) => classifier.dispose(),
      onError: (Object _) {},
    );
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

      // Small round buttons at the bottom right, the same size and theme
      // colors as Profile's + New list button. They stay put while the
      // mood rows scroll.
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Opens the camera/gallery selection menu.
          _MoodActionButton(
            heroTag: 'imageMoodButton',
            tooltip: 'Choose an image',
            onPressed: _classifyingImage ? null : _showImageSourceChooser,
            busy: _classifyingImage,
            icon: Icons.image_outlined,
          ),
          const SizedBox(height: 12),
          // Starts or stops voice mood detection.
          _MoodActionButton(
            heroTag: 'voiceMoodButton',
            tooltip: _isListening ? 'Stop listening' : 'Describe your mood',
            onPressed: _isListening ? _stopListening : _startListening,
            active: _isListening,
            icon: _isListening ? Icons.mic : Icons.mic_none,
          ),
        ],
      ),
    );
  }
}

/// A small round button in the theme's button colors, like Profile's
/// + New list. [active] swaps the colors (the mic while listening);
/// [busy] shows a spinner instead of the icon.
class _MoodActionButton extends StatelessWidget {
  const _MoodActionButton({
    required this.heroTag,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.active = false,
    this.busy = false,
  });

  final String heroTag;
  final String tooltip;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool active;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = active ? colors.onPrimary : colors.primary;
    final foreground = active ? colors.primary : colors.onPrimary;
    return FloatingActionButton.small(
      heroTag: heroTag,
      tooltip: tooltip,
      onPressed: onPressed,
      backgroundColor: background,
      foregroundColor: foreground,
      shape: CircleBorder(
        // A ring in the button color keeps the swapped mic visible
        side: active
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide.none,
      ),
      child: busy
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: foreground,
              ),
            )
          : Icon(icon),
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