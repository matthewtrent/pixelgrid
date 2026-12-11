import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A client whose remote manifest is valid but empty, so app tests see only
/// the bundled puzzles and never touch the network.
http.Client emptyRemote() => MockClient(
  (_) async => http.Response(
    jsonEncode({'version': 1, 'puzzles': <Object>[]}),
    200,
    headers: {'content-type': 'application/json'},
  ),
);

/// A client that serves [body] with [status] and counts requests.
class ScriptedClient extends http.BaseClient {
  ScriptedClient(this.respond);

  /// Called for each request. Return a response or throw.
  Future<http.Response> Function(http.Request request) respond;

  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    final response = await respond(request as http.Request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

/// A manifest body with one square, all-filled puzzle per entry.
String manifestBody(Map<String, int> idToSize, {String name = 'Remote'}) =>
    jsonEncode({
      'version': 1,
      'puzzles': [
        for (final e in idToSize.entries)
          {
            'id': e.key,
            'name': '$name ${e.key}',
            'creator': 'Server',
            'solution': List.filled(e.value, '1' * e.value),
          },
      ],
    });
