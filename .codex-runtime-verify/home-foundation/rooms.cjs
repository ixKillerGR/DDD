const fs = require("fs"), path = require("path");
const base = ".codex-runtime-verify/home-foundation";
const rooms = [
 {id:"Kitchen",folder:"Kitchen",label:"Kitchen",node:"🍳 Kitchen",zone:"home.kitchen",origin:[4651,-2469],background:"Kitchen_Background",
 props:[["Counter","Kitchen_Counter",81,163, [82,209,219,37]],["Refrigerator","Kitchen_Refrigerator",319,127,[321,209,50,37]]]},
 {id:"Bathroom",folder:"Bathroom",label:"Bathroom",node:"🚿 Bathroom",zone:"home.bathroom",origin:[2617,-2469],background:"Bathroom_Background",
 props:[["Tub","Bathroom_Tub",35,186,[39,210,108,37]],["Toilet","Bathroom_Toilet",225,185,[228,210,23,31]],["Basin","Bathroom_Basin",345,175,[355,210,23,30]]]},
 {id:"AlexBedroom",folder:"Bedroom",label:"Alex's bedroom",node:"AlexBedroom",zone:"home.alex_bedroom",origin:[390,-2469],background:"Alex_Bedroom_Background",
 props:[["Bookcase","Bedroom_Bookcase",40,148,[41,209,55,31]],["Nightstand","Bedroom_Nightstand",309,192,[312,208,37,32]],["Bed","Bedroom_Bed",367,178,[369,209,117,46]]]},
 {id:"Upstairs",folder:"UpstairsHallway",label:"Upstairs hallway",node:"🪜 Upstairs",zone:"home.upstairs_hallway",origin:[386,-667],background:"Upstairs_Hallway_Background",
 props:[["Console","Hallway_Console",245,183,[246,209,82,27]],["StairsDown","Hallway_Stairs",6,432,null]]}
];
const living = {id:"LivingRoom",folder:"Room",node:"🛋️ LivingRoom",zone:"environment_a",origin:[347,242],
 props:[["Stairs","LivingRoom_Stairs",0,154,null],["Desk","Computer_Desk",122,177,[122,211,76,41]],["KitchenThreshold","LivingRoom_Kitchen_Threshold",479,279,null]]};
const routes = [
 [living,"ToKitchen",[490,321],[12,42],[452,321],rooms[0],"ToLivingRoom",[9,312],[12,43],[49,312]],
 [living,"ToUpstairs",[60,348],[83,12],[60,387],rooms[3],"ToLivingRoom",[59,450],[82,12],[59,416]],
 [rooms[3],"ToBedroom",[45,216],[51,10],[45,251],rooms[2],"ToHallway",[43,473],[52,10],[43,444]],
 [rooms[3],"ToBathroom",[432,216],[51,10],[432,251],rooms[1],"ToHallway",[435,473],[52,10],[435,444]]
];
module.exports={rooms,living,routes};

