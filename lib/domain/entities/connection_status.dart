enum LinkState {
  /// DEMO mode: data is simulated, no broker involved.
  demo,
  disconnected,
  connecting,
  connected,
  reconnecting,
  error;

  bool get isLive => this == LinkState.connected || this == LinkState.demo;

  String get label => switch (this) {
        LinkState.demo => 'Simulated',
        LinkState.disconnected => 'Offline',
        LinkState.connecting => 'Connecting',
        LinkState.connected => 'Online',
        LinkState.reconnecting => 'Reconnecting',
        LinkState.error => 'Error',
      };
}

class ConnectionStatus {
  const ConnectionStatus(this.state, {this.message});

  static const demo = ConnectionStatus(LinkState.demo);
  static const disconnected = ConnectionStatus(LinkState.disconnected);

  final LinkState state;

  /// Human readable detail for errors. Never contains credentials.
  final String? message;
}
