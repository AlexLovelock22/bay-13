#ifndef PLACE
#define PLACE
// The map's made this many times bigger than it's drawn (RCRiver.bigger), and so than every picture of it: what heights and shade are kept in.
uniform float bigger = 1.0;
const float STAYS = 17.0; // RCRiver.WATER: the one height that's the same

// How high something in one of those pictures really is, and the other way round.
float high_up(float drawn) {
	return STAYS + (drawn - STAYS) * bigger;
}

float as_drawn(float high) {
	return STAYS + (high - STAYS) / bigger;
}
#endif
