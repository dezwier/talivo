import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bundled landscape behind the free-talk card.
const String kTalksFreeTalkAsset = 'assets/images/talks/free_talk.jpg';

/// Landscape behind the last-chat / continue card.
const String kTalksContinueAsset = 'assets/images/talks/weekend_plans.jpg';

/// Shared backdrop for grammar-article talk cards.
const String kTalksArticlesAsset = 'assets/images/talks/articles.jpg';

enum TalkTopicCategory { rolePlay, dailyLife, travel, culture, debate }

/// A curated Talks starter. Titles are localized; [kickoff] is English for the model.
class TalkTopic {
  const TalkTopic({
    required this.id,
    required this.category,
    required this.assetPath,
    required this.kickoff,
  });

  final String id;
  final TalkTopicCategory category;
  final String assetPath;
  final String kickoff;

  String title(AppLocalizations l10n) {
    switch (id) {
      case 'order_cafe':
        return l10n.talksTopicOrderCafe;
      case 'shopping':
        return l10n.talksTopicShopping;
      case 'directions':
        return l10n.talksTopicDirections;
      case 'meet_someone':
        return l10n.talksTopicMeetSomeone;
      case 'introduce_professionally':
        return l10n.talksTopicIntroduceProfessionally;
      case 'doctor':
        return l10n.talksTopicDoctor;
      case 'weekend_plans':
        return l10n.talksTopicWeekendPlans;
      case 'food':
        return l10n.talksTopicFood;
      case 'family':
        return l10n.talksTopicFamily;
      case 'work_school':
        return l10n.talksTopicWorkSchool;
      case 'hobbies':
        return l10n.talksTopicHobbies;
      case 'weather':
        return l10n.talksTopicWeather;
      case 'home':
        return l10n.talksTopicHome;
      case 'trip':
        return l10n.talksTopicTrip;
      case 'culture':
        return l10n.talksTopicCulture;
      case 'opinion':
        return l10n.talksTopicOpinion;
      default:
        return id;
    }
  }

  String categoryLabel(AppLocalizations l10n) {
    switch (category) {
      case TalkTopicCategory.rolePlay:
        return l10n.talksCategoryRolePlay;
      case TalkTopicCategory.dailyLife:
        return l10n.talksCategoryDailyLife;
      case TalkTopicCategory.travel:
        return l10n.talksCategoryTravel;
      case TalkTopicCategory.culture:
        return l10n.talksCategoryCulture;
      case TalkTopicCategory.debate:
        return l10n.talksCategoryDebate;
    }
  }
}

const List<TalkTopic> kTalkTopics = [
  TalkTopic(
    id: 'order_cafe',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/order_cafe.jpg',
    kickoff: 'Role-play ordering food and drinks at a café.',
  ),
  TalkTopic(
    id: 'shopping',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/shopping.jpg',
    kickoff:
        'Role-play going shopping and asking about sizes, prices, and colours.',
  ),
  TalkTopic(
    id: 'directions',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/directions.jpg',
    kickoff: 'Role-play asking for and giving directions in a town.',
  ),
  TalkTopic(
    id: 'meet_someone',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/meet_someone.jpg',
    kickoff: 'Role-play meeting someone new and making small talk.',
  ),
  TalkTopic(
    id: 'introduce_professionally',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/introduce_professionally.jpg',
    kickoff:
        'Role-play introducing yourself professionally: your name, role, and what you do, then a short handshake conversation.',
  ),
  TalkTopic(
    id: 'doctor',
    category: TalkTopicCategory.rolePlay,
    assetPath: 'assets/images/talks/doctor.jpg',
    kickoff: 'Role-play a visit to the doctor and describing how you feel.',
  ),
  TalkTopic(
    id: 'weekend_plans',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/weekend_plans.jpg',
    kickoff:
        'Talk about weekend plans, what you did last weekend, and what you like to do.',
  ),
  TalkTopic(
    id: 'food',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/food.jpg',
    kickoff: 'Talk about food, cooking, and favourite meals.',
  ),
  TalkTopic(
    id: 'family',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/family.jpg',
    kickoff: 'Talk about family and friends.',
  ),
  TalkTopic(
    id: 'work_school',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/work_school.jpg',
    kickoff: 'Talk about a typical day at work or school.',
  ),
  TalkTopic(
    id: 'hobbies',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/hobbies.jpg',
    kickoff: 'Talk about hobbies and free time.',
  ),
  TalkTopic(
    id: 'weather',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/weather.jpg',
    kickoff: 'Talk about the weather and how it changes your plans.',
  ),
  TalkTopic(
    id: 'home',
    category: TalkTopicCategory.dailyLife,
    assetPath: 'assets/images/talks/home.jpg',
    kickoff: 'Talk about home and the neighbourhood.',
  ),
  TalkTopic(
    id: 'trip',
    category: TalkTopicCategory.travel,
    assetPath: 'assets/images/talks/trip.jpg',
    kickoff: 'Talk about planning a trip and places you would like to visit.',
  ),
  TalkTopic(
    id: 'culture',
    category: TalkTopicCategory.culture,
    assetPath: 'assets/images/talks/culture.jpg',
    kickoff: 'Talk about local culture, traditions, and everyday customs.',
  ),
  TalkTopic(
    id: 'opinion',
    category: TalkTopicCategory.debate,
    assetPath: 'assets/images/talks/opinion.jpg',
    kickoff:
        'Share an opinion about an everyday choice and ask the learner what they think.',
  ),
];

/// Hidden kickoff background so the partner can discuss a read grammar lesson.
String talkArticleKickoffContext(GrammarCatalogFeature article) {
  final title = article.displayTitle;
  final blurb = article.articleDescription.trim();
  final buffer = StringBuffer(
    'The learner just read a grammar lesson titled "$title".',
  );
  if (blurb.isNotEmpty) {
    buffer.write(' Blurb: $blurb.');
  }
  buffer.write(
    ' Discuss the ideas conversationally at their level. '
    'Do not lecture or quiz unless it feels natural.',
  );
  return buffer.toString();
}
