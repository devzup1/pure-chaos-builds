extends RefCounted
## Release highlights, newest first. The full notes ship with the Windows build.
const NOTES={
	"2.13.5": [
		"Choose Windowed, Borderless or Fullscreen and set your resolution in the launcher or in the game. Auto follows your desktop or window size.",
		"Busy fights run more smoothly. The game prepares spell effects during loading and spreads traffic and building updates across frames.",
		"Dust now covers the rubble as a building lands. Shadows no longer show through the cloud.",
		"Objects thrown into shallow water drift away from shore before sinking. Bubbles follow them down and sand kicks up when they reach the seabed.",
		"Doctor Doom attacks 15% less often. His city blast and Wanda's primary and charged attacks have new effects.",
		"Hulk's transformation and first roar have new gamma effects and shock waves. His recovery animation now plays through after a knockback.",
		"Wanda's charged magic stays aligned with her hands during fast flight."
	],
	"2.13.4": [
		"Choose Hulk or Doctor Doom before entering Combat. Earn six Scarlet Runes to summon your chosen boss.",
		"Doom steals your powers through a giant pylon. Throw cars into its shield or fire from a distance to break it and reclaim Awakening.",
		"Charged shots track Doom during his fight. Launch him through buildings with a charged shot or a vehicle, but repeated hits meet more resistance.",
		"Knock Doom into the water and he bursts back out firing missiles. His awakened barrage now travels at 70% of fast flight speed.",
		"At 25% health, Doom targets Starlake. You have 15 seconds to reach the bridge or get clear of the city.",
		"New cinematic sound effects accompany the power drain, the pylon collapse and the final showdown. The explosion fades into rubble in one continuous shot.",
		"Doom's pylon reflects the skyline in brushed steel and brass. Dust now follows the falling tower all the way to the ground.",
		"Thrown buildings explode after six seconds in the air. Primary bolts that miss fade away without exploding.",
		"Destroyed buildings and streetlights go dark. Cars and pedestrians stay out of the ruins until a new game.",
		"Traffic stops spawning on the bridge after the blast. Drivers heading toward the ruins turn around and merge into the lane back to Eastmere.",
		"Sea foam follows the waves along the shoreline. The city blast meets the water in a ring of spray.",
		"Open Changelog in PlayPureChaos to revisit release notes. In the game, scroll long entries with the mouse wheel, Page Up and Page Down, or the controller shoulder buttons."
	],
	"2.13.3": [
		"Doom's bomb is one giant, solid ball of green fire. Nothing covers the camera any more, the scene has its old length, and the whole city is drawn however far away it is.",
		"Doom tears a green portal open in the ground with two thick, crackling beams, and the pylon rises out of it.",
		"Awakened Doom attacks 10 % more often and has a new attack: eight seconds of missiles that follow Wanda for three seconds each.",
		"When Doom throws Wanda she flies through the buildings in her way, roofs too. Breaking free of his grip takes a tenth fewer presses.",
		"A red X marks the powers the pylon has stolen."
	],
	"2.13.2": [
		"Doom's bomb burns deep green, swallows the city and then rolls over the camera. Nothing of the city can be seen while it goes.",
		"When the dust parts, only black ground and rubble are left: no trees, lamps, cars or people.",
		"The camera shakes hard and fast while the bomb goes off. The camera shake option sets how much."
	],
	"2.13.1": [
		"Burn marks follow the slope of the beach and the bridge, so the ground no longer cuts them off.",
		"Hulk no longer lies about on the beach. He lands on his feet and jumps straight back to the road.",
		"The bridge has steady traffic and people walking across. Streets are busier and stay busy as Wanda runs or flies through them."
	],
	"2.13.0": [
		"Doom's pylon unfolds when it is out: feet dig into the ground, plates and a crown open, gears turn. Wanda's power streams into it from her whole body.",
		"Beams stop on the body they hit, with a bright core, sharp shards and sparks. This includes the end of the Hulk.",
		"Doom's rise and throw run in one smooth shot, and he stays in view. The explosion covers the whole city before the buildings go. Captions are gone.",
		"Thrown buildings bring down others on their way and explode harder. Doom has 60 % more health, his pylon 30 %.",
		"Fire surrounds Doom and Wanda once they awaken, and her wings grow out of her back. Awakening cannot be used twice.",
		"The camera moves a little as Wanda runs and flies, much more when she is knocked down, and shakes lightly at large magic explosions."
	],
	"2.12.0": [
		"Both cities have beaches now, with rocks, shells, driftwood, dune grass and umbrellas. Waves run up the sand.",
		"The water is clear at the shore, then turquoise, then deep blue. Foam gathers on sand and around rocks, and far water mirrors the sky.",
		"Footprints stay in the sand for a while. The waves wash away those near the water.",
		"Street lamps, car lights and magic have a soft halo. Cars light the road ahead and glow red behind.",
		"Soft shade gathers under furniture and cars, in corners and in gaps. The edges of walls and boxes are rounded and catch the light."
	],
	"2.11.16": [
		"Doom's cutscenes are new, with clear shots and short captions. The view of the falling city is free of haze, and the portal is plain green.",
		"New attack: Doom grabs you with his magic. Mash jump to break free, or he throws you into a tall building and you cannot recover until you land.",
		"Doom and his pylon have twice the health. His sounds are much louder, and his energy ball and attacks have finer detail and clean edges.",
		"Everywhere outside the red walls is now safe from the falling ball.",
		"Awakening has a longer, more dramatic scene. Motion blur now covers the sky and fast turns evenly, and Wanda stays sharp."
	],
	"2.11.15": [
		"Doctor Doom has new, snappier animations. He aims his arm at you, leans into flight, flinches when hit and his cape moves with the wind.",
		"Doom no longer gets stuck in buildings or on walls, and he keeps some distance instead of standing inside you.",
		"The cars he throws reach you more reliably. Roofs and the bridge deck stop his lightning."
	],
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

