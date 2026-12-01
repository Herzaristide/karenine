#version 440
// L'effet « génie » du panneau de droite (panels/SidePanel.qml), vers la
// droite : l'image du panneau ouvert, posée sur une grille, s'engouffre
// dans le bouton de son onglet, dans la barre des sessions au bord droit
// (panels/SessionBar.qml), comme une fenêtre de macOS dans un Dock vertical.
// Le même mouvement que genie.vert, les axes échangés.
//
// `t` va de 0 (ouvert) à 1 (rentré). D'abord le bord droit se resserre vers
// le bouton et le haut et le bas s'incurvent ; puis tout glisse dans
// l'entonnoir, chaque colonne prenant la hauteur de l'endroit où elle se
// trouve.

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float itemW;
    float itemH;
    // Le bouton, en y dans l'item : où l'entonnoir aboutit, au bord droit.
    float buttonT;
    float buttonB;
};

out gl_PerVertex { vec4 gl_Position; };

void main() {
    vec2 uv = qt_MultiTexCoord0;
    qt_TexCoord0 = uv;

    float bend = smoothstep(0.0, 0.55, t);
    float slide = smoothstep(0.3, 1.0, t);

    // Le glissement : tout se tasse vers la droite.
    float x = mix(uv.x, 1.0, slide) * itemW;

    // La hauteur à cet endroit : celle du bouton au bord droit, celle du
    // panneau à gauche.
    float f = 1.0 - x / itemW;              // 0 à droite, 1 à gauche
    float neck = 1.0 - smoothstep(0.0, mix(0.15, 1.0, bend), f);
    float k = mix(bend * neck, 1.0, slide);
    float top = mix(0.0, buttonT, k);
    float bottom = mix(itemH, buttonB, k);
    float y = mix(top, bottom, uv.y);

    gl_Position = qt_Matrix * vec4(x, y, 0.0, 1.0);
}
