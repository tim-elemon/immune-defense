local Boarding = require("../src/shared/Boarding")

assert(#Boarding.roster({}, { 1, 2, 3, 4, 5 }) == 4)
local kept = Boarding.roster({ 3, 5 }, { 1, 2, 3, 4, 5 })
assert(kept[1] == 3 and kept[2] == 5, "those already waiting keep their place")
assert(#Boarding.roster({ 1, 2 }, { 2 }) == 1)

assert(Boarding.tick(nil, 0, 1, 15, 5) == nil)
assert(Boarding.tick(9, 0, 1, 15, 5) == nil, "an empty pad forgets its countdown")
assert(Boarding.tick(nil, 1, 1, 15, 5) == 15)
assert(Boarding.tick(9, 1, 1, 15, 5) == 8)
assert(Boarding.tick(9, 4, 1, 15, 5) == 5, "a full pad leaves sooner")
assert(Boarding.tick(3, 4, 1, 15, 5) == 2, "but never later")
assert(Boarding.tick(0.2, 1, 1, 15, 5) == 0)

print("test_boarding ok")
