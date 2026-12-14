# Airwallex readiness: Mainland China platform entity

**Status: qualification required. This document is not evidence of Airwallex approval or legal advice.**

## LikeDo decision

- Intended operating / contracting entity: a company registered in Mainland China.
- Preferred provider to qualify first: Airwallex.
- Integration posture: keep the payment-provider interface provider-neutral until Airwallex confirms the exact platform products, fund flows, seller countries, and payout destinations available to this Mainland China entity in writing.
- Do not enable live checkout, capture, seller settlement, or refunds based only on a general business-account approval.

## What public Airwallex documentation currently establishes

1. **Business-account application is supported for Mainland China entities.** Airwallex's eligible-country list maps Mainland China to the Hong Kong Airwallex entity. This only establishes an application path, not approval or access to every product.
   - https://help.airwallex.com/hc/en-gb/articles/4408591334937-Eligible-Countries-and-Territories
   - https://help.airwallex.com/hc/en-gb/articles/900001756926-Apply-for-an-Airwallex-account-businesses-registered-in-mainland-China

2. **The ordinary Payments acceptance eligibility page lists Mainland China as limited to Afterpay / Clearpay acceptance.** Therefore LikeDo must not assume that a Mainland China company can activate general global card/local-method acquiring through the standard Payments product.
   - https://help.airwallex.com/hc/en-gb/articles/900006304303-How-do-I-get-access-to-Airwallex-s-Payments-product

3. **Payments for Platforms is a distinct product.** Public docs describe connected-account onboarding, platform fees, split flows, and either Airwallex acquiring or a PSP-agnostic model where another acquirer processes pay-ins and Airwallex supports payout/fund flows. The public overview does not, by itself, establish that a Mainland China incorporated platform entity is eligible for each model.
   - https://www.airwallex.com/docs/payments-for-platforms/understanding-payments-for-platforms
   - https://www.airwallex.com/docs/payments-for-platforms/use-cases/payments-for-marketplaces
   - https://www.airwallex.com/docs/payments-for-platforms/choose-your-payments-for-platforms-solution

4. **Mainland China CNY local payouts have declared-use restrictions.** Public documentation describes supported cases such as cross-border B2C e-commerce goods trade where the goods are exported from China, and requires declarant and order information. This is not proof that creator earnings, digital goods, services, or every marketplace seller payout can be paid locally in CNY.
   - https://www.airwallex.com/docs/payouts/payout-network/china
   - https://help.airwallex.com/hc/en-gb/articles/4633986370447-Guide-to-making-payments-to-China

5. **Mainland China account application materials** may include business licence, authorised person's identity, UBO identity, ownership chart, and an online-marketplace questionnaire where applicable.
   - https://help.airwallex.com/hc/zh-cn/articles/900001756926-%E4%B8%AD%E5%9B%BD%E5%A4%A7%E9%99%86%E4%BC%81%E4%B8%9A%E5%BC%80%E6%88%B7%E6%89%80%E9%9C%80%E6%96%87%E4%BB%B6

## Written confirmation required from Airwallex

Before provider-specific production integration, obtain written answers for the exact Mainland China company:

1. Can this Mainland China incorporated company be approved as the **platform entity** for Payments for Platforms, not merely as a business-account customer?
2. Is **Full Connected Account** marketplace model available to this platform entity? If not, is **Ledger Account** model available?
3. Can Airwallex process shopper pay-ins for this entity? List the supported shopper countries, presentment currencies, payment methods, and settlement currencies.
4. If Airwallex acquiring is unavailable, can the platform use the **PSP-agnostic** model with a separate licensed/acquiring PSP? Which PSPs and settlement flows are accepted?
5. Which seller onboarding countries and seller types are supported (companies and individuals)? What KYB/KYC is required?
6. Can seller proceeds be split after the platform fee? Who legally owns funds at each stage, and which entity is merchant of record / seller of record?
7. Which seller payout destinations and currencies are supported, especially Mainland China? Are creator earnings, digital-content revenue, services, and physical-goods sales treated differently?
8. What evidence, declarations, order records, export documents, reserves, rolling holds, chargeback liabilities, refund flows, and negative-balance obligations apply?
9. Are live-streaming, user-generated content, digital goods, subscriptions, creator monetisation, and marketplace operations acceptable business activities?
10. What are the onboarding, API access, sandbox, production activation, and ongoing compliance requirements for this specific entity?

## Go / no-go gates

- **Gate A - platform entity approval:** Airwallex confirms the Mainland China company can be onboarded for the specific Payments for Platforms product.
- **Gate B - pay-in path:** at least one lawful and commercially usable pay-in/acquirer route is approved for LikeDo's target shopper countries.
- **Gate C - seller model:** seller onboarding, beneficial ownership/KYC, fund ownership, platform fee, split and payout capabilities are confirmed for the actual seller countries and seller types.
- **Gate D - Mainland China payout:** the intended recipient types and business categories are expressly supported; do not infer creator payouts from goods-export payout support.
- **Gate E - legal and compliance:** counsel and Airwallex confirm the marketplace's licensing, cross-border funds flow, consumer refunds, tax, AML, sanctions, and data obligations.

Only after these gates are satisfied should the Airwallex adapter be enabled in production.

## Engineering guardrails already reflected in LikeDo

- Keep provider identity and provider event handling behind a provider-neutral payment boundary.
- Treat server-finalized order amount and currency as authoritative; never accept a client-supplied amount.
- Verify webhook signatures before calling the verified-event ledger RPC.
- Enforce idempotency and provider event uniqueness.
- Never mark an order paid from a client callback or redirect alone.
- Keep inventory reservation expiry, payment capture, refunds, disputes, and seller settlement as distinct states.
- Do not store card PAN/CVV or raw sensitive payment credentials.
- Keep live payment unavailable until provider approval, credentials, webhook verification, and staging end-to-end tests are complete.

## Current implementation boundary

PR #18 links payment intents to the authoritative payment transaction ledger and synchronizes intent status. It does **not** integrate Airwallex, charge a card, verify an Airwallex webhook signature, issue refunds, or deploy the pending database migration.

PR #18: https://github.com/Binn-Luo/likedo-app/pull/18
