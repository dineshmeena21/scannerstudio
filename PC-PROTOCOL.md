# Phone Scanner protocol

The mobile app connects to the Windows receiver over a local WebSocket.

## Pairing QR code

The receiver displays a QR code with this local URL:

```text
http://<laptop-ip>:17891/pair?code=<pairing-code>
```

The native Android app reads the laptop address and temporary code from the QR
image, then opens the WebSocket automatically. Manual address/port/code entry
is also available on Android. Local receiver traffic is not encrypted.

## Endpoint

```text
ws://<laptop-ip>:17891/scan?code=<pairing-code>
```

The pairing code is regenerated whenever the receiver starts. A client with a wrong code receives HTTP 401 before the WebSocket upgrade.

## Health check

```text
GET http://<laptop-ip>:17891/health
```

This returns a small JSON response when the receiver is reachable.

## Scan message

```json
{
  "barcode": "8901234567890",
  "format": "ean13",
  "timestamp": "2026-09-03T10:30:00.000Z",
  "messageId": "d0950843-1937-4f73-a354-2e38e1f93021"
}
```

Rules:

- `barcode` is required and is limited to 4096 characters.
- control characters are removed by the receiver before output;
- `format` is optional and informational;
- `timestamp` is optional and informational;
- `messageId` is optional, opaque and echoed in receipts (Android sends a UUID);
- messages larger than 64 KiB are rejected.

## Server responses

On connection:

```json
{"type":"welcome","message":"Phone Scanner receiver connected"}
```

After an accepted scan:

```json
{"type":"ack","barcode":"8901234567890","messageId":"d0950843-1937-4f73-a354-2e38e1f93021"}
```

After invalid input:

```json
{"type":"error","message":"Invalid scan message"}
```

An acknowledgement means receiver arrival, NOT completed keyboard/clipboard
output or saved history. UI processing is asynchronous and may block duplicates.
Android allows one pending scan, pauses immediately, waits up to five seconds,
then marks a missing receipt Unconfirmed without retransmitting.
Late receipts after that timeout are not used to change the recorded status;
the user must inspect the PC. Reconnects do not replay data.

Old receivers without messageId are supported by matching the one pending
barcode. The server strips control characters and truncates long values;
new message IDs correlate receipts even if the normalized value differs.
There is no durable idempotency store or exactly-once delivery guarantee.
