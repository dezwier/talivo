import 'dart:async';
import 'package:flutter/material.dart';

/// Controller for managing description generation polling.
class DictionaryDescriptionController extends ChangeNotifier {
  String? _descriptionTaskId;
  String? _descriptionStatus; // 'running', 'completed', 'cancelled', 'failed', 'cancelling'
  Map<String, dynamic>? _descriptionProgress;
  Timer? _descriptionPollingTimer;
  bool _isGeneratingDescriptions = false;
  
  // Getters
  bool get isGeneratingDescriptions => _isGeneratingDescriptions;
  String? get descriptionStatus => _descriptionStatus;
  Map<String, dynamic>? get descriptionProgress => _descriptionProgress;
  String? get descriptionTaskId => _descriptionTaskId;
  
  void startGeneration(String taskId, Map<String, dynamic> initialProgress) {
    _isGeneratingDescriptions = true;
    _descriptionTaskId = taskId;
    _descriptionStatus = 'running';
    _descriptionProgress = initialProgress;
    notifyListeners();
  }
  
  void updateStatus(String status, Map<String, dynamic>? progress) {
    _descriptionStatus = status;
    _descriptionProgress = progress;
    
    // Check if task is complete, cancelled, or failed
    if (status == 'completed' || status == 'cancelled' || status == 'failed') {
      _isGeneratingDescriptions = false;
      _descriptionPollingTimer?.cancel();
    }
    
    notifyListeners();
  }
  
  void startPolling({
    required Future<Map<String, dynamic>> Function() pollFunction,
    required VoidCallback onComplete,
  }) {
    _descriptionPollingTimer?.cancel();
    _descriptionPollingTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (_descriptionTaskId == null) {
        timer.cancel();
        return;
      }

      try {
        final result = await pollFunction();
        final status = result['status'] as String;
        final progress = result['progress'] as Map<String, dynamic>;
        
        updateStatus(status, progress);
        
        // If completed, trigger reload
        if (status == 'completed') {
          onComplete();
        }
      } catch (e) {
        // Continue polling on error, but log it
        print('Error polling task status: $e');
      }
    });
  }
  
  void stopGeneration() {
    _isGeneratingDescriptions = false;
    _descriptionTaskId = null;
    _descriptionStatus = null;
    _descriptionProgress = null;
    _descriptionPollingTimer?.cancel();
    notifyListeners();
  }
  
  @override
  void dispose() {
    _descriptionPollingTimer?.cancel();
    super.dispose();
  }
}
