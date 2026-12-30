class_name SimBalance
extends RefCounted
## Time compression. Real cars need months to wear out; these keep upkeep relevant in play.

const WEAR := 6.0  ## part wear and oil aging per km
const FUEL := 4.0
const ELECTRICAL := 30.0  ## battery drain and charge
const AMBIENT := 24.0  ## outside temperature, deg C
