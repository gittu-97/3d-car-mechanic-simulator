class_name AchievementCatalog
extends RefCounted
## Goals and what they count. Pure data; Career does the counting.

## id: [name, description, statistic, target, XP]
const ACHIEVEMENTS := {
	&"first_job": ["Open for business", "Finish a job for a customer", &"jobs", 1, 25],
	&"jobs_10": ["Regular customers", "Finish 10 jobs", &"jobs", 10, 100],
	&"jobs_30": ["Talk of the town", "Finish 30 jobs", &"jobs", 30, 300],
	&"excellent_5": ["Perfectionist", "Earn the bonus for excellent work 5 times", &"excellent", 5, 100],
	&"all_kinds": ["Seen it all", "Finish every kind of job", &"job_kinds", 16, 400],
	&"earned_1000": ["Four figures", "Earn $1,000 with repairs", &"earned", 1000, 75],
	&"earned_10000": ["Going concern", "Earn $10,000 with repairs", &"earned", 10000, 300],
	&"parts_1": ["Greasy hands", "Fit a part", &"parts_fitted", 1, 15],
	&"parts_50": ["Master mechanic", "Fit 50 parts", &"parts_fitted", 50, 200],
	&"engine": ["Heart transplant", "Fit an engine", &"engines_fitted", 1, 100],
	&"km_10": ["Test drive", "Drive 10 km", &"km", 10, 50],
	&"km_100": ["Road warrior", "Drive 100 km", &"km", 100, 250],
	&"speed_120": ["In a hurry", "Reach 120 km/h", &"top_speed", 120, 50],
	&"speed_180": ["Flat out", "Reach 180 km/h", &"top_speed", 180, 150],
	&"litres_100": ["Good customer", "Buy 100 litres of fuel", &"litres", 100, 50],
	&"towed": ["It happens", "Call roadside assistance", &"tows", 1, 10],
	&"debt": ["Back on your feet", "Pay off your tab", &"tabs_paid", 1, 50],
	&"car_2": ["Two-car garage", "Buy a car", &"cars_bought", 1, 100],
	&"collector": ["Collector", "Have owned every model", &"models_owned", 4, 400],
	&"upgrade_1": ["First upgrade", "Fit an upgrade", &"upgrades", 1, 50],
	&"tuner": ["No stone unturned", "Bring every upgrade on one car to stage 3", &"full_upgrades", 7, 400],
	&"road_10": ["Beyond the horizon", "Get 10 km out on the desert road", &"road_km", 10, 150],
	&"road_50": ["Where is everybody?", "Get 50 km out on the desert road", &"road_km", 50, 500],
	&"wreck": ["Finders keepers", "Get a wreck on the desert road going", &"wrecks", 1, 200],
	&"saucer": ["We are not alone", "Bring down a flying saucer", &"saucers", 1, 400],
	&"mint": ["Like new", "Bring one of your cars to 97 % overall", &"best_condition", 97, 200],
}
