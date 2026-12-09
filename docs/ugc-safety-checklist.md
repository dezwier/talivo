# UGC Safety Checklist

This checklist covers additional controls to ship and operate user-generated content (UGC) safely at scale.

Use statuses per line item:
- [ ] Not started
- [~] In progress
- [x] Done
- [n/a] Not applicable

## 1. Policy and Product Rules

- [ ] Publish Community Guidelines in-app (clear examples of allowed vs prohibited content).
- [ ] Publish a dedicated UGC policy covering cards, deck titles, profile names (avatars are a fixed shared set, no uploads), comments/messages (if added later), and metadata.
- [ ] Define a repeat-offender policy (warning thresholds, temporary restrictions, permanent bans).
- [ ] Define penalties by severity (e.g., violent threat = immediate lock; spam = escalating timeout).
- [ ] Define child-safety policy and escalation path for child sexual abuse material (CSAM) and grooming.
- [ ] Define impersonation and fraud policy (identity misuse, scam links, payment fraud).
- [ ] Define misinformation/unsafe-instruction policy (medical, legal, self-harm, dangerous acts).
- [ ] Define policy for synthetic/manipulated media if users can upload images.

## 2. Abuse Prevention by Design

- [ ] Add rate limits and cooldowns for high-risk actions (account creation, friend/share requests, card creation bursts, reports).
- [ ] Add anti-spam heuristics (duplicate text/image detection, repeated invites, rapid account graph expansion).
- [ ] Add trust scoring/risk signals (account age, report history, block counts, prior moderation actions).
- [ ] Add progressive friction for risky accounts (captcha/challenge, posting limits, temporary review queue).
- [ ] Restrict links and unsafe file types in UGC fields where possible.
- [ ] Add user-level and content-level shadow restrictions for abusive behavior while investigation is ongoing.

## 3. Detection and Moderation Pipeline

- [ ] Add automated pre-screening where feasible (text toxicity, slur detection, image nudity/violence hash checks).
- [ ] Add post-publication scanning jobs for existing content (retroactive detection after model/rule updates).
- [ ] Define moderation SLAs by severity:
  - Critical safety risk: immediate response
  - Illegal content: priority queue
  - Harassment/spam: standard queue
- [ ] Capture immutable moderation evidence snapshots (content, reporter reason, timestamps, actor IDs).
- [ ] Add moderator action taxonomy (remove, restrict, age-gate, warning, temp suspend, permanent ban).
- [ ] Add dual-review requirement for irreversible actions when feasible.
- [ ] Add appeal workflow with independent second review.

## 4. Reporting UX and User Safety Controls

- [ ] Expand report reasons with policy-mapped categories (harassment, hate, sexual content, violence, scams, impersonation, IP infringement, other).
- [ ] Let users include optional context and screenshots where legally safe.
- [ ] Acknowledge receipt of report and communicate outcome states (received, under review, action taken/no action).
- [ ] Add mute, hide, and visibility controls in addition to block.
- [ ] Add "limit who can contact/share with me" settings (friends only, nobody, custom).
- [ ] Add emergency/help resources for self-harm threats and acute safety cases by region.

## 5. Child Safety and Age Handling

- [ ] Implement age-gating and age declaration at onboarding.
- [ ] Apply stricter defaults for minors (private profile defaults, reduced discoverability, interaction limits).
- [ ] Ensure parental consent mechanism where required by local law.
- [ ] Prohibit sexualized content involving minors and codify zero-tolerance enforcement.
- [ ] Train moderators on child-safety escalation, preservation, and lawful reporting obligations.

## 6. Legal, Regulatory, and Platform Compliance

- [ ] Maintain Terms & Conditions that specifically govern UGC rights, licenses, prohibited behavior, and enforcement.
- [ ] Maintain Privacy Policy sections covering moderation processing and safety-related retention.
- [ ] Add IP infringement notice-and-takedown process (DMCA-style globally adaptable workflow).
- [ ] Define legal hold and evidence preservation process for law-enforcement requests.
- [ ] Define transparency obligations by region (e.g., notice, explanation, appeal timing).
- [ ] Map responsibilities for DSA-like obligations if operating in EU at relevant scale.
- [ ] Ensure App Store / Play policy alignment for user reporting and moderation commitments.

## 7. Data Governance and Security

- [ ] Define retention windows for reports, moderation logs, and removed content.
- [ ] Minimize stored PII in moderation tools (need-to-know views, masked data by default).
- [ ] Add role-based access control for moderators and admin dashboard actions.
- [ ] Add full audit logs for moderation decisions and admin actions.
- [ ] Encrypt sensitive moderation evidence at rest and in transit.
- [ ] Add secure backup/restore strategy that respects deletion and legal hold constraints.

## 8. Moderator Operations

- [ ] Create moderation playbooks per incident type (harassment, threats, doxxing, CSAM, spam, impersonation).
- [ ] Train moderators on policy interpretation and consistency.
- [ ] Add QA sampling for moderator decisions.
- [ ] Add wellness protocol for moderators handling disturbing content.
- [ ] Maintain on-call rotation for critical safety incidents.
- [ ] Run periodic tabletop exercises for high-severity incidents.

## 9. Transparency and User Trust

- [ ] Publish enforcement principles (what action types exist and why).
- [ ] Notify affected users when content/account action is taken (unless prohibited by law/safety).
- [ ] Provide specific reason codes in action notices.
- [ ] Publish periodic trust-and-safety metrics internally (and externally when ready).
- [ ] Track false-positive/false-negative trends for moderation systems.

## 10. Metrics and Continuous Improvement

- [ ] Track abuse prevalence per feature (friend requests, deck sharing, cards, profile).
- [ ] Track report-to-action time and policy-consistency rates.
- [ ] Track recidivism after warnings/restrictions.
- [ ] Track user safety sentiment and support burden.
- [ ] Maintain a quarterly UGC risk review with product, legal, and engineering.

## 11. Incident Response and Escalation

- [ ] Define incident severity levels and owners.
- [ ] Define cross-functional escalation path (Trust & Safety, legal, engineering, leadership).
- [ ] Create emergency kill switches (disable sharing, freeze new uploads, read-only mode).
- [ ] Define communication templates for users and regulators when required.
- [ ] Perform post-incident reviews with concrete remediation deadlines.

## 12. Launch Gate (Go / No-Go)

- [ ] Community Guidelines published and linked in-app.
- [ ] Terms & Conditions and Privacy Policy updated for UGC.
- [ ] Reporting and blocking UX tested end-to-end.
- [ ] Moderator tooling and audit logs validated.
- [ ] High-risk content handling path tested (including legal escalation).
- [ ] On-call coverage confirmed for launch window.
- [ ] Legal review completed for target launch regions.
