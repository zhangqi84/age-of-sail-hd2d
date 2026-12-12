# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M06-TRADE-C41
func test_investment_support_redistributes_remainder_in_country_order() -> void:
	assert_eq(InvestmentRules.support([50, 20, 20, 10, 0, 0], 0, 700, 100), [57, 17, 18, 8, 0, 0])
	assert_eq(InvestmentRules.support([80, 20, 0, 0, 0, 0], 6, 500, 100), [77, 18, 0, 0, 0, 0])
	assert_eq(
		InvestmentRules.support([0, 1, 20, 20, 20, 20], 0, 1900, 100), [19, 0, 15, 15, 16, 16]
	)
	assert_eq(InvestmentRules.controller([75, 0, 0, 80, 0, 0]), 3)
	assert_eq(InvestmentRules.reward(49999, 900, 900), 1)


## ACC-M06-SERVICE-C04
func test_pub_truncation_and_signed_payment_refund() -> void:
	assert_eq(PubRules.atmosphere(19, 1, 500, 79), 19)
	assert_eq(PubRules.atmosphere(19, 50, 500, 79), 100)
	assert_eq(PubRules.recruit_limit(30, 500, 2, 200, 10000), 30)
	assert_eq(PubRules.recruit_payment(2000, 20), -25536)
	assert_eq(PubRules.recruit_refund(20, 100, 7), 140)
	assert_eq(RosterRules.drink_loyalty(70, 2, 2, true), 100)
