import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

void showCreateTopicDialog(BuildContext context) {
  final authProvider = Provider.of<AuthProvider>(context, listen: false);
  final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
  final userId = authProvider.currentUser?.id;
  
  if (userId == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Please log in to create topics'),
      ),
    );
    return;
  }

  final titleController = TextEditingController();
  final descriptionController = TextEditingController();
  final iconController = TextEditingController();
  String? visibility = 'private';
  bool isCreating = false;

  showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Create Topic Island'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title field
              TextField(
                controller: titleController,
                enabled: !isCreating,
                decoration: InputDecoration(
                  labelText: 'Title',
                  hintText: 'Enter topic title',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              // Icon field
              TextField(
                controller: iconController,
                enabled: !isCreating,
                decoration: InputDecoration(
                  labelText: 'Icon',
                  hintText: 'Enter a single emoji',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
              const SizedBox(height: 12),
              // Description field
              TextField(
                controller: descriptionController,
                enabled: !isCreating,
                decoration: InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Enter topic description',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                textCapitalization: TextCapitalization.sentences,
                minLines: 2,
                maxLines: 4,
              ),
              const SizedBox(height: 12),
              // Visibility selector
              DropdownButtonFormField<String>(
                value: visibility,
                decoration: InputDecoration(
                  labelText: 'Visibility',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'private',
                    child: Text('Private'),
                  ),
                  DropdownMenuItem(
                    value: 'public',
                    child: Text('Public'),
                  ),
                ],
                onChanged: isCreating ? null : (value) {
                  setDialogState(() {
                    visibility = value;
                  });
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isCreating ? null : () {
              Navigator.of(dialogContext).pop();
              titleController.dispose();
              descriptionController.dispose();
              iconController.dispose();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: isCreating ? null : () async {
              final title = titleController.text.trim();
              if (title.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a title'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }

              setDialogState(() {
                isCreating = true;
              });

              final result = await TopicService.createTopic(
                title,
                userId: userId,
                description: descriptionController.text.trim().isNotEmpty
                    ? descriptionController.text.trim()
                    : null,
                icon: iconController.text.trim().isNotEmpty
                    ? iconController.text.trim()
                    : null,
                visibility: visibility,
              );

              setDialogState(() {
                isCreating = false;
              });

              if (result['success'] == true) {
                // Refresh topics provider to get the new topic
                await topicsProvider.refresh();
                
                if (context.mounted) {
                  Navigator.of(dialogContext).pop();
                  titleController.dispose();
                  descriptionController.dispose();
                  iconController.dispose();
                  
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Topic created successfully!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } else {
                final errorMessage = result['error'] as String? ?? 'Failed to create topic';
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(errorMessage),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: isCreating
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Text('Create'),
          ),
        ],
      ),
    ),
  );
}

