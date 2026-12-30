// tex 0 copied, premultiplied, times extra0.x. Also puts layers and events on top.
void main() { o_color = texture(u_tex[0], v_uv) * u_extra[0].x; }
