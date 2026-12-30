extends RefCounted
## Release highlights, newest first. The full notes ship with the Windows build.
const NOTES={
	"2.11.14": [
		"Game Over follows Wanda's landing. Restart during the Hulk fight returns you to the start of the fight in the same city.",
		"Banner's camera stays clear. Hulk breaks streetlights. His charged clap deals 65 to 90 damage across the map. Smash reaches 38 metres.",
		"Hulk leaps off docks and through buildings. When launched, he bounces three times and slides. He cancels interrupted throws.",
		"Patrols spot Wanda in flight. In Seen, the minimap flashes red and blue. Five seconds out of sight restores Searching and vision cones.",
		"Landing ends Awakening's flight effects. PlayPureChaos shows changes after updates. Motion blur is stronger and charged shots are quieter."
	],
	"2.11.13": [
		"PlayPureChaos shows a progress bar and percentage while an update downloads.",
		"The bar stays full while the launcher verifies the download. You can cancel to play offline."
	],
	"2.11.12": [
		"PlayPureChaos can now check GitHub Releases for updates when it opens.",
		"Choose Updates in the standalone launcher to set your repository. You can cancel a download and play offline."
	],
	"2.11.11": [
		"Blink and phasing now share a three-second cooldown. Watch the countdown on the Blink icon.",
		"Collapsing buildings rumble as they fall. The sound slows and fades as the rubble settles."
	],
	"2.11.10": [
		"Check my PC in the launcher recommends graphics settings for your hardware. You can review them before applying.",
		"Awakening now recharges in 120 seconds from cast. Its effects last 22 seconds."
	],
	"2.11.9": [
		"Hulk now has 1,560 HP, up from 1,300.",
		"Wanda's Chaos bolts have a wider glow and trail. They deal the same damage."
	],
	"2.11.8": [
		"Wanda regenerates health 10% more slowly. Officers and soldiers wait longer between shots.",
		"Tanks and all helicopters fire rockets. Hulk's thunderclap now shows when to break his guard and when it breaks."
	],
	"2.11.7": [
		"Change graphics, gameplay, sound and controls from the launcher before you play.",
		"Choose Back to launcher to save changes. Play starts the game."
	],
	"2.11.6": [
		"Worker threads now blend Wanda's movement, pose airborne characters, update outdoor rubble and check which trees and props are visible.",
		"Ray tracing reuses the city's vehicle models and debris keeps its color between updates."
	],
	"2.11.5": [
		"Fixed missing scenery and broken images when switching from Standard or NVIDIA DLSS to AMD FSR 2.2 in Settings."
	],
	"2.11.4": [
		"Open Settings or Controls in the launcher to adjust the game before you play.",
		"Rebind the six quick casts and pause in Controls. The wheel shows the shortcuts you choose.",
		"Starlake has a new city ambience with the bustle of pedestrians and traffic.",
		"Wanda has lighter footsteps on the street and indoors."
	],
	"2.11.3": [
		"Hulk has new comic-book lettering for his entrance and defeat. The health bar shows just HULK.",
		"The minimap moved to the bottom left. Your Scarlet Runes, destruction points and countdown now sit in the top right.",
		"The title screen shows the current version and opens the Changelog."
	],
	"2.11.2": [
		"Buildings sink into a cloud of dust before the walls break apart. The ground floor stays visible as the rest comes down.",
		"Falling buildings and dust clear the camera's view during Hulk's arrival.",
		"Hulk clenches his fists and turns his knuckles forward as he roars."
	],
	"2.11.1": [
		"The camera sits higher over Wanda's shoulder for a clearer view ahead.",
		"Hulk attacks more often, makes longer leaps and follows turns in the air. He can grab you after a charge or from a wall.",
		"Hulk throws cars without using them for cover."
	],
	"2.11.0": [
		"Hulk can crash through roofs and floors, even while holding Wanda. He can also shield himself with a car and throw it.",
		"Wanda charges her blast in front of her palms. Wait for the gold ring before releasing it.",
		"Hulk grew by 15 percent. A field of view slider lets you adjust the closer camera."
	],
	"2.10.1": [
		"Wanda's earlier gameplay animations returned alongside the new title and standing idle.",
		"Banner and Hulk regained their earlier arrival sequence through the transformation, roar and clap."
	],
	"2.10.0": [
		"New Blender animations cover Wanda, Hulk, Banner, civilians, police and soldiers.",
		"Wanda's long hair settles back over her shoulders after a deep bend."
	],
	"2.9.1": [
		"The 2.8.2 animations returned for Wanda, Hulk, the arrival sequence and the people of Starlake."
	],
	"2.9.0": [
		"Strong powers recharge in Combat and Sandbox. The power wheel and equipped glyph show the countdown.",
		"Hulk can adjust his jump in the air and commits to his landing in the final 0.14 seconds.",
		"Display settings gained motion blur. Parks have localized mist, the bay has rippled reflections and the skyline fades into blue haze.",
		"Prepared wall geometry, batched effects and fewer decorative fragments smooth out busy fights."
	],
	"2.8.2": [
		"Movement and camera turns now interpolate between simulation steps for smoother motion.",
		"PlayStation icons, controller remapping, vibration and a new Controller tab make gamepad controls easier to customize."
	],
	"2.8.1": [
		"Settings gained separate tabs for Display, World, Gameplay and Sound.",
		"Click a setting to choose an option or drag a slider. The frame rate limit offers eight choices."
	],
	"2.8.0": [
		"Hulk gained Drag and Hulk Smash. In a rage he uses Sky Grab and Building Peel more often.",
		"Blasts send cars and people away from Wanda. Trees gain detailed leaves and fade near the camera.",
		"Heavy fights use fewer crowd and rubble updates when the game falls behind."
	],
	"2.7.0": [
		"Hulk's rage meter unlocks Sky Grab, Building Peel and a charged thunderclap.",
		"Heavy hits can send Wanda through buildings. Hulk can burst back out of the bay.",
		"Bolts follow a target when the reticle turns red."
	],
	"2.6.1": [
		"Drivers check for space before entering a junction and reverse when they block each other."
	],
	"2.6.0": [
		"Hulk's attacks gained clearer wind-ups and follow-through. His transformation now unfolds in three surges.",
		"Wanda steps into casts and bends her knees as she lands. The battle theme starts as Hulk emerges."
	],
	"2.4.0": [
		"Possession gained Detonate, along with new jumps, falls and landings.",
		"Awakening unlocks a high-speed boost that destroys nearby structures. Low flight leaves a trail of spray across the bay."
	],
	"2.3.2": [
		"Drivers yield at junctions and steer around wrecks. Civilians avoid each other and find their way back into shops.",
		"Heavy impacts can knock people out. Matter Shift can revive them."
	],
	"2.3.1": [
		"Cars turn at the waterfront. Piers, quay walls and brickwork around broken windows have solid collision.",
		"The bay has clearer shallows and improved reflections. Spray follows fast flight close to the surface."
	],
	"2.3.0": [
		"Eastmere opened across the suspension bridge, with its own shops, parks and traffic.",
		"Starlake gained changing weather, wet streets, thunder and underwater flight.",
		"Ray tracing and distant trees received visual fixes."
	],
	"2.2.0": [
		"Sandbox and Combat begin on a South Quay rooftop overlooking the city.",
		"A short loading screen covers transitions between modes."
	],
	"2.1.1": [
		"Wanda holds her firing hand on target while moving or flying.",
		"Running backwards gained its own stride, with shorter steps and softer knees."
	],
	"2.1.0": [
		"Starlake gained a 20-minute day and night cycle, with changing window lights and moonlight.",
		"Settings lets you hold the time still or jump to a different hour."
	],
	"2.0.0": [
		"Sky-colored haze gives the distant skyline more depth. Display settings gained DLSS, FSR 2.2 and ray tracing.",
		"Charged blasts and Repulsion gained recharge times.",
		"Flight carries momentum into a fall. A high-speed landing can trigger a chaos explosion."
	],
	"1.9.0": [
		"Hair moves with Wanda's turns and flight across all nine outfits. She holds a flame on the title screen.",
		"Chaos magic gained new ribbons, shockwaves and lightning. Powerful spells gained countdowns in Sandbox."
	],
	"1.8.1": [
		"Roof collisions improved around terraces, towers and rooftop equipment.",
		"Falling buildings shed debris. Time Reversal pulls the rubble back as the walls rise."
	]
}

