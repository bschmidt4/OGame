#[compute]
#version 450
// Writes how many tufts were chosen into the commands that draw them.
layout(local_size_x = 1) in;
layout(set = 0, binding = 0, std430) readonly buffer Tally { uint count[8]; };
layout(set = 0, binding = 1, std430) writeonly buffer Near { uint near_[]; };
layout(set = 0, binding = 2, std430) writeonly buffer Middle { uint middle_[]; };
layout(set = 0, binding = 3, std430) writeonly buffer Far { uint far_[]; };
layout(push_constant, std430) uniform Most { uint most; uint pad[3]; } p;

void main() { // the second of: corners, instances, first corner, offset, first instance
	near_[1] = min(count[0], p.most);
	middle_[1] = min(count[1], p.most);
	far_[1] = min(count[2], p.most);
}
