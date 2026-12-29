import 'package:chaukath/core/utils/currency_formatter.dart';
import 'package:chaukath/data/repositories/api_repositories.dart';
import 'package:chaukath/data/repositories/contracts.dart';
import 'package:chaukath/providers/app_providers.dart';
import 'package:chaukath/shared/models/domain_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConvRepo implements ConversationRepository {
  int createCalls = 0;

  @override
  Future<List<ConversationThread>> listConversations() async => [];

  @override
  Future<ConversationThread> createConversation({
    String? projectId,
    String? title,
  }) async {
    createCalls++;
    return ConversationThread(
      id: '11111111-1111-1111-1111-111111111111',
      title: title ?? 'New Chat',
      updatedAt: DateTime.now(),
      messages: const [],
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
    required List<MessageAttachment> attachments,
    required String modelKey,
    required List<String> enabledPluginKeys,
    DesignConcept? selectedDesign,
  }) async {
    return ChatMessage(
      id: 'reply-1',
      role: MessageRole.assistant,
      content: 'Reply to: $text',
      createdAt: DateTime.now(),
    );
  }
}

void main() {
  group('CurrencyFormatter', () {
    test('formats INR with Indian grouping', () {
      expect(CurrencyFormatter.format(42999), '₹42,999');
      expect(CurrencyFormatter.format(125000), '₹1,25,000');
    });

    test('formats compact lakh ranges', () {
      expect(
        CurrencyFormatter.formatCompactRange(120000, 150000),
        '₹1.2L – ₹1.5L est.',
      );
    });
  });

  group('Structured Bedrock JSON parsing', () {
    test('hydrates products, cost breakdown, designs and suggestions', () {
      final msg = parseMessageJson({
        'id': 'm-1',
        'role': 'assistant',
        'content': 'Here are curated warm living room picks.',
        'created_at': '2026-12-25T10:00:00Z',
        'attachments': [],
        'metadata_json': {
          'is_mock': false,
          'suggestions': ['Add a rug', 'Change lighting'],
          'products': [
            {
              'id': 'p-1',
              'name': 'Sofa – Modern Beige Linen',
              'category': 'Furniture',
              'price': 42999,
              'seller': {
                'id': 's-1',
                'business_name': 'Kora Living Studio',
                'city': 'Bengaluru',
                'rating': 4.8,
                'is_verified': true,
              },
            },
          ],
          'cost_breakdown': {
            'title': 'Estimated Budget',
            'total_min': 120000,
            'total_max': 150000,
            'items': [
              {
                'category': 'Furniture',
                'description': 'Sofa & coffee table',
                'amount_min': 55000,
                'amount_max': 65000,
              },
            ],
          },
        },
      });

      expect(msg.role, MessageRole.assistant);
      expect(msg.isMockSimulated, isFalse);
      expect(msg.products.length, 1);
      expect(msg.products.first.price, 42999);
      expect(msg.costBreakdown, isNotNull);
      expect(msg.costBreakdown!.items.length, 1);
      expect(msg.suggestions, ['Add a rug', 'Change lighting']);
    });
  });

  group('ChatController conversation lifecycle', () {
    test('starts fresh draft, avoids duplicate empty drafts, and switches cleanly', () async {
      final container = ProviderContainer(
        overrides: [
          conversationRepoProvider.overrideWithValue(_FakeConvRepo()),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(chatControllerProvider.notifier);
      final initial = container.read(chatControllerProvider);
      expect(initial.conversations.length, 1);

      // Sending a message makes the current conversation non-empty.
      await notifier.sendMessage('Design my study');
      final afterSend = container.read(chatControllerProvider);
      expect(afterSend.messages.length, 3);
      final firstId = afterSend.activeConversationId;

      // Starting a new chat switches to a fresh draft with welcome message only.
      notifier.startNewConversation();
      final fresh = container.read(chatControllerProvider);
      expect(fresh.activeConversationId, isNot(firstId));
      expect(fresh.activeConversationId, startsWith('draft-'));
      expect(fresh.messages.length, 1);
      expect(fresh.messages.first.role, MessageRole.assistant);
      expect(fresh.conversations.length, 2);

      // Tapping New Chat again while already on an empty draft does not duplicate.
      notifier.startNewConversation();
      final stillFresh = container.read(chatControllerProvider);
      expect(stillFresh.activeConversationId, fresh.activeConversationId);
      expect(stillFresh.conversations.length, 2);

      // Switching back to the previous conversation restores its messages.
      await notifier.openConversation(firstId);
      final reopened = container.read(chatControllerProvider);
      expect(reopened.activeConversationId, firstId);
      expect(reopened.messages.length, 3);
    });
  });
}
