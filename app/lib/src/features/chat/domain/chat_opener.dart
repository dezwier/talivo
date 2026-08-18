enum ChatOpener { userFirst, agentTopic }

const ChatOpener chatDefaultOpener = ChatOpener.agentTopic;

extension ChatOpenerApi on ChatOpener {
  String get apiValue => this == ChatOpener.userFirst ? 'user' : 'agent';
}
