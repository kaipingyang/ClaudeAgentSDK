# Create a ConversationResetMessage

Emitted when the session's conversation is replaced without ending the
connection (for example after `/clear`). Running totals on later
`ResultMessage`s restart from zero. Mirrors the Python SDK v0.2.137.

## Usage

``` r
ConversationResetMessage(new_conversation_id, uuid, session_id)
```

## Arguments

- new_conversation_id:

  Character. Identifier of the fresh conversation (not the `session_id`
  of later messages).

- uuid:

  Character. Message id.

- session_id:

  Character. The session that was reset.

## Value

Object of class `ConversationResetMessage`.
