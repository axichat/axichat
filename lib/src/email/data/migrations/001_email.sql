-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (C) 2025-present Eliot Lew, Axichat Developers

ALTER TABLE messages ADD COLUMN delta_chat_id INTEGER;
ALTER TABLE messages ADD COLUMN delta_msg_id INTEGER;
ALTER TABLE chats ADD COLUMN delta_chat_id INTEGER;
ALTER TABLE chats ADD COLUMN email_address TEXT;
