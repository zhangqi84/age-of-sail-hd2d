# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE
extends GutTest


## ACC-M07-PEOPLE-C12
func test_yearly_increments_and_wraps_every_record() -> void:
	var ordinary: Person = Person.new()
	ordinary.age = 10
	var maximum: Person = Person.new()
	maximum.age = 255
	var persons: Array[Person] = [ordinary, maximum]
	PersonAgingRules.yearly(persons)
	assert_eq(ordinary.age, 11)
	assert_eq(maximum.age, 0)


## ACC-M07-PEOPLE-C11
func test_yearly_accepts_empty_collection() -> void:
	var persons: Array[Person] = []
	PersonAgingRules.yearly(persons)
	assert_true(persons.is_empty())
