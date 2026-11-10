// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/address_tools.dart';

const String websiteBackendBaseUrl = 'https://axi.chat';
const String axichatHomeUrl = websiteBackendBaseUrl;
const String feedbackEmail = 'feedback@axi.chat';
const String registerUrl = 'https://axi.chat/register';
const String plansUrl = 'https://axi.chat/plans/';
const String billingUrl = 'https://axi.chat/billing/';
const String statusUrl = 'https://status.axi.chat';
const String termsUrl = 'https://axi.chat/axichat_terms.pdf';
const String privacyUrl = 'https://axi.chat/axichat_privacy.pdf';
const String licenseUrl = 'https://axi.chat/license.txt';
const String websiteUrl = websiteBackendBaseUrl;
const String donateUrl = 'https://axi.chat/donate';
const String mastodonUrl = 'https://mastodon.social/@axichat';
const String githubUrl = 'https://github.com/axichat/axichat';

bool isFeedbackEmailAddress(String? address) {
  return sameBareAddress(address, feedbackEmail);
}
