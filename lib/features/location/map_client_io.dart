import 'dart:io';

import 'package:http/http.dart';
import 'package:http/io_client.dart';
import 'package:http/retry.dart';

/// OpenStreetMap asks for no more than two downloads at a time.
Client mapClient() =>
    RetryClient(IOClient(HttpClient()..maxConnectionsPerHost = 2), retries: 1);
