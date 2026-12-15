package com.locnguyen.sakuraguitar.gl3d

import android.opengl.GLES30
import android.util.Log

data class StudioMaterialSpec(
    val r: Float,
    val g: Float,
    val b: Float,
    val a: Float = 1.0f,
    val roughness: Float = 0.50f,
    val metalness: Float = 0.0f,
    val subsurface: Float = 0.0f,
    val emissionR: Float = 0.0f,
    val emissionG: Float = 0.0f,
    val emissionB: Float = 0.0f,
    val isDoubleSided: Boolean = false
)

class StudioProgramHandles(
    val programId: Int,
    val uViewProjLoc: Int,
    val uModelLoc: Int,
    val uBoneMatricesLoc: Int,
    val uCameraPosLoc: Int,
    val uBaseColorLoc: Int,
    val uMaterialParamsLoc: Int,
    val uEmissionLoc: Int,
    val uDoubleSidedLoc: Int
)

object GlslShaders {
    private const val LOG_TAG = "SakuraGlslShaders"

    const val ATTR_POSITION_LOC = 0
    const val ATTR_NORMAL_LOC = 1
    const val ATTR_BONE_INDICES_LOC = 2
    const val ATTR_BONE_WEIGHTS_LOC = 3
    const val MAX_RIG_BONES = 22

    // Warm studio scene clear color (#F1ECE1) matching iOS Hand3DCoachView
    const val STAGE_BG_R = 0xF1 / 255.0f
    const val STAGE_BG_G = 0xEC / 255.0f
    const val STAGE_BG_B = 0xE1 / 255.0f

    // Exact material palette matching iOS Hand3DCoachView
    val MAT_HUMAN_SKIN = StudioMaterialSpec(
        r = 0xDC / 255.0f,
        g = 0x9C / 255.0f,
        b = 0x77 / 255.0f,
        roughness = 0.58f,
        metalness = 0.0f,
        subsurface = 0.28f,
        isDoubleSided = true
    )

    val MAT_FINGERNAIL = StudioMaterialSpec(
        r = 0xF8 / 255.0f,
        g = 0xE4 / 255.0f,
        b = 0xDA / 255.0f,
        roughness = 0.20f,
        metalness = 0.04f,
        subsurface = 0.10f,
        isDoubleSided = true
    )

    val MAT_ROSEWOOD = StudioMaterialSpec(
        r = 0x3D / 255.0f,
        g = 0x24 / 255.0f,
        b = 0x1A / 255.0f,
        roughness = 0.62f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_MAPLE_NECK = StudioMaterialSpec(
        r = 0xD7 / 255.0f,
        g = 0xA8 / 255.0f,
        b = 0x76 / 255.0f,
        roughness = 0.52f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_BONE_NUT = StudioMaterialSpec(
        r = 0xFA / 255.0f,
        g = 0xF5 / 255.0f,
        b = 0xEA / 255.0f,
        roughness = 0.38f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_NICKEL_FRET = StudioMaterialSpec(
        r = 0xDC / 255.0f,
        g = 0xE1 / 255.0f,
        b = 0xEA / 255.0f,
        roughness = 0.22f,
        metalness = 0.88f,
        isDoubleSided = true
    )

    val MAT_PEARL_INLAY = StudioMaterialSpec(
        r = 0xF6 / 255.0f,
        g = 0xF1 / 255.0f,
        b = 0xE3 / 255.0f,
        roughness = 0.22f,
        metalness = 0.08f,
        isDoubleSided = true
    )

    val MAT_SPRUCE_TOP = StudioMaterialSpec(
        r = 0xDF / 255.0f,
        g = 0xB4 / 255.0f,
        b = 0x78 / 255.0f,
        roughness = 0.44f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_IVORY_BINDING = StudioMaterialSpec(
        r = 0xFA / 255.0f,
        g = 0xF6 / 255.0f,
        b = 0xEE / 255.0f,
        roughness = 0.30f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_PICKGUARD_TORTOISE = StudioMaterialSpec(
        r = 0x2C / 255.0f,
        g = 0x15 / 255.0f,
        b = 0x0E / 255.0f,
        roughness = 0.22f,
        metalness = 0.04f,
        isDoubleSided = true
    )

    val MAT_MAHOGANY_BODY = StudioMaterialSpec(
        r = 0xBC / 255.0f,
        g = 0x60 / 255.0f,
        b = 0x26 / 255.0f,
        roughness = 0.46f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_SOUNDHOLE_DARK = StudioMaterialSpec(
        r = 0x16 / 255.0f,
        g = 0x0E / 255.0f,
        b = 0x0A / 255.0f,
        roughness = 0.95f,
        metalness = 0.0f,
        isDoubleSided = true
    )

    val MAT_ROSETTE_GOLD = StudioMaterialSpec(
        r = 0xD4 / 255.0f,
        g = 0x9B / 255.0f,
        b = 0x4B / 255.0f,
        roughness = 0.32f,
        metalness = 0.55f,
        isDoubleSided = true
    )

    val MAT_CORAL_PICK = StudioMaterialSpec(
        r = 0xF4 / 255.0f,
        g = 0x5D / 255.0f,
        b = 0x79 / 255.0f,
        roughness = 0.34f,
        metalness = 0.08f,
        isDoubleSided = true
    )

    val MAT_CAPO_BRUSHED_GOLD = StudioMaterialSpec(
        r = 0xD9 / 255.0f,
        g = 0xA4 / 255.0f,
        b = 0x38 / 255.0f,
        roughness = 0.24f,
        metalness = 0.84f,
        isDoubleSided = false
    )

    val MAT_CAPO_SILICONE_PAD = StudioMaterialSpec(
        r = 0x1F / 255.0f,
        g = 0x23 / 255.0f,
        b = 0x28 / 255.0f,
        roughness = 0.85f,
        metalness = 0.02f,
        isDoubleSided = false
    )

    val FINGER_BAND_RGB: Map<Int, FloatArray> = mapOf(
        1 to floatArrayOf(0x38 / 255.0f, 0xBD / 255.0f, 0xF8 / 255.0f), // Sky (#38BDF8)
        2 to floatArrayOf(0x22 / 255.0f, 0xC5 / 255.0f, 0x5E / 255.0f), // Emerald (#22C55E)
        3 to floatArrayOf(0xFA / 255.0f, 0xCC / 255.0f, 0x15 / 255.0f), // Gold (#FACC15)
        4 to floatArrayOf(0xFB / 255.0f, 0x71 / 255.0f, 0x85 / 255.0f)  // Coral (#FB7185)
    )

    val STRUM_GLOW_GOLD_RGB = floatArrayOf(0xFA / 255.0f, 0xCC / 255.0f, 0x15 / 255.0f)
    val MIC_VERIFIED_EMERALD_RGB = floatArrayOf(0x22 / 255.0f, 0xC5 / 255.0f, 0x5E / 255.0f)
    val NUT_OPEN_EMERALD_RGB = floatArrayOf(0x22 / 255.0f, 0xC5 / 255.0f, 0x5E / 255.0f)
    val NUT_MUTED_ROSE_RGB = floatArrayOf(0xE1 / 255.0f, 0x1D / 255.0f, 0x48 / 255.0f)

    fun stageMaterialForName(name: String): StudioMaterialSpec {
        return when (name) {
            "Mat_Rosewood" -> MAT_ROSEWOOD
            "Mat_MapleNeck" -> MAT_MAPLE_NECK
            "Mat_BoneNut" -> MAT_BONE_NUT
            "Mat_NickelFret" -> MAT_NICKEL_FRET
            "Mat_PearlInlay" -> MAT_PEARL_INLAY
            "Mat_SpruceTop" -> MAT_SPRUCE_TOP
            "Mat_IvoryBinding" -> MAT_IVORY_BINDING
            "Mat_PickguardTortoise" -> MAT_PICKGUARD_TORTOISE
            "Mat_MahoganyBody" -> MAT_MAHOGANY_BODY
            "Mat_SoundholeDark" -> MAT_SOUNDHOLE_DARK
            "Mat_RosetteGold" -> MAT_ROSETTE_GOLD
            "Mat_CoralPick" -> MAT_CORAL_PICK
            "Mat_HumanSkin" -> MAT_HUMAN_SKIN
            "Mat_Fingernail" -> MAT_FINGERNAIL
            else -> MAT_HUMAN_SKIN
        }
    }

    fun stringMaterial(
        isBass: Boolean,
        isClassical: Boolean,
        emissionRgb: FloatArray? = null,
        emissionStrength: Float = 0f
    ): StudioMaterialSpec {
        val r: Float
        val g: Float
        val b: Float
        val metalness: Float
        val roughness: Float
        if (isBass) {
            if (isClassical) {
                r = 0xD2 / 255.0f
                g = 0xD0 / 255.0f
                b = 0xCA / 255.0f
                metalness = 0.68f
            } else {
                r = 0xD8 / 255.0f
                g = 0x9C / 255.0f
                b = 0x4E / 255.0f
                metalness = 0.80f
            }
            roughness = 0.34f
        } else {
            if (isClassical) {
                r = 0xF5 / 255.0f
                g = 0xF2 / 255.0f
                b = 0xEA / 255.0f
                metalness = 0.15f
                roughness = 0.38f
            } else {
                r = 0xEC / 255.0f
                g = 0xEF / 255.0f
                b = 0xF5 / 255.0f
                metalness = 0.80f
                roughness = 0.20f
            }
        }
        val er = if (emissionRgb != null && emissionStrength > 0f) emissionRgb[0] * emissionStrength else 0f
        val eg = if (emissionRgb != null && emissionStrength > 0f) emissionRgb[1] * emissionStrength else 0f
        val eb = if (emissionRgb != null && emissionStrength > 0f) emissionRgb[2] * emissionStrength else 0f
        return StudioMaterialSpec(
            r = r,
            g = g,
            b = b,
            roughness = roughness,
            metalness = metalness,
            emissionR = er,
            emissionG = eg,
            emissionB = eb,
            isDoubleSided = false
        )
    }

    /**
     * #version 300 es GPU 4-Bone Linear Blend Skinning Vertex Shader.
     * Transforms each of the 7,720 anatomical left-hand vertices by up to 4 weighted bone matrices
     * from uBoneMatrices[22], matching iOS SceneKit SCNSkinner within < 0.001 units.
     */
    val SKINNED_HAND_VERTEX_SHADER: String = """
#version 300 es
precision highp float;

layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec4 aBoneIndices;
layout(location = 3) in vec4 aBoneWeights;

uniform mat4 uViewProj;
uniform mat4 uBoneMatrices[22];

out vec3 vWorldPos;
out vec3 vWorldNormal;

void main() {
    int j0 = clamp(int(aBoneIndices.x + 0.5), 0, 21);
    int j1 = clamp(int(aBoneIndices.y + 0.5), 0, 21);
    int j2 = clamp(int(aBoneIndices.z + 0.5), 0, 21);
    int j3 = clamp(int(aBoneIndices.w + 0.5), 0, 21);

    float wSum = aBoneWeights.x + aBoneWeights.y + aBoneWeights.z + aBoneWeights.w;
    vec4 w = (wSum > 0.0001) ? (aBoneWeights / wSum) : vec4(1.0, 0.0, 0.0, 0.0);

    mat4 skinMatrix = w.x * uBoneMatrices[j0]
                    + w.y * uBoneMatrices[j1]
                    + w.z * uBoneMatrices[j2]
                    + w.w * uBoneMatrices[j3];

    vec4 worldPos = skinMatrix * vec4(aPosition, 1.0);
    vWorldPos = worldPos.xyz;

    vec3 skinnedNormal = mat3(skinMatrix) * aNormal;
    float nLen = length(skinnedNormal);
    vWorldNormal = (nLen > 0.00001) ? (skinnedNormal / nLen) : vec3(0.0, 0.0, 1.0);

    gl_Position = uViewProj * worldPos;
}
""".trimIndent()

    /**
     * #version 300 es Static & Procedural Stage Vertex Shader.
     * Used for the 14 acoustic guitar stage meshes, right-hand pick, procedural 3D strings,
     * nut open/muted beads, 3D bullseye target halos, All-String Sky Barre Clamp, and Brushed-Gold 3D Capo.
     */
    val STATIC_STAGE_VERTEX_SHADER: String = """
#version 300 es
precision highp float;

layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec3 aNormal;

uniform mat4 uViewProj;
uniform mat4 uModel;

out vec3 vWorldPos;
out vec3 vWorldNormal;

void main() {
    vec4 worldPos = uModel * vec4(aPosition, 1.0);
    vWorldPos = worldPos.xyz;

    // Supports non-uniform scale (e.g. procedural string cylinder segments scaled along Y)
    mat3 linearM = mat3(uModel);
    mat3 normalMatrix = transpose(inverse(linearM));
    vec3 transformedNormal = normalMatrix * aNormal;
    float nLen = length(transformedNormal);
    vWorldNormal = (nLen > 0.00001) ? (transformedNormal / nLen) : vec3(0.0, 0.0, 1.0);

    gl_Position = uViewProj * worldPos;
}
""".trimIndent()

    /**
     * #version 300 es Physically-Based Warm Studio Lighting Fragment Shader.
     * Replicates iOS Hand3DCoachView's 4-light studio rig (Key + Fill + Back Rim + Warm Daylight Ambient)
     * with GGX microfacet specular, Schlick Fresnel, soft skin subsurface wrap, and ACES-inspired filmic curve.
     */
    val STUDIO_PBR_FRAGMENT_SHADER: String = """
#version 300 es
precision highp float;

in vec3 vWorldPos;
in vec3 vWorldNormal;

uniform vec3 uCameraPos;
uniform vec4 uBaseColor;       // rgb = base albedo (sRGB), a = opacity
uniform vec3 uMaterialParams;  // x = roughness, y = metalness, z = skin subsurface wrap
uniform vec3 uEmission;        // rgb = emissive glow (active bands, target halos, gold/emerald strings)
uniform float uDoubleSided;    // 1.0 for double-sided meshes, 0.0 otherwise

out vec4 fragColor;

const float PI = 3.14159265359;

float distributionGGX(vec3 N, vec3 H, float roughness) {
    float a = roughness * roughness;
    float a2 = a * a;
    float NdotH = max(dot(N, H), 0.0);
    float NdotH2 = NdotH * NdotH;
    float denom = (NdotH2 * (a2 - 1.0) + 1.0);
    return a2 / max(PI * denom * denom, 0.0001);
}

float geometrySchlickGGX(float NdotV, float roughness) {
    float r = roughness + 1.0;
    float k = (r * r) / 8.0;
    return NdotV / max(NdotV * (1.0 - k) + k, 0.0001);
}

float geometrySmith(vec3 N, vec3 V, vec3 L, float roughness) {
    float NdotV = max(dot(N, V), 0.0);
    float NdotL = max(dot(N, L), 0.0);
    return geometrySchlickGGX(NdotV, roughness) * geometrySchlickGGX(NdotL, roughness);
}

vec3 fresnelSchlick(float cosTheta, vec3 F0) {
    return F0 + (1.0 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

vec3 evaluateLight(
    vec3 N,
    vec3 V,
    vec3 L,
    vec3 radiance,
    vec3 albedoLinear,
    float roughness,
    float metalness,
    float subsurface,
    vec3 F0
) {
    vec3 H = normalize(V + L);
    float NdotV = max(dot(N, V), 0.001);
    float rawNdotL = dot(N, L);
    float NdotL = max(rawNdotL, 0.0);

    // Soft anatomical skin subsurface wrap so knuckles & finger sides shade warmly
    float wrappedDiffuse = max((rawNdotL + subsurface) / (1.0 + subsurface), 0.0);
    vec3 warmScatter = vec3(1.0, 0.72, 0.58) * subsurface * max(0.0, wrappedDiffuse - NdotL) * 0.55;

    float NDF = distributionGGX(N, H, roughness);
    float G = geometrySmith(N, V, L, roughness);
    vec3 F = fresnelSchlick(max(dot(H, V), 0.0), F0);

    vec3 numerator = NDF * G * F;
    float denominator = 4.0 * NdotV * max(NdotL, 0.001) + 0.0001;
    vec3 specular = numerator / denominator;

    vec3 kS = F;
    vec3 kD = (vec3(1.0) - kS) * (1.0 - metalness);

    vec3 diffuseTerm = kD * albedoLinear / PI * (mix(NdotL, wrappedDiffuse, subsurface * 0.65) + warmScatter);
    return (diffuseTerm + specular * NdotL) * radiance;
}

void main() {
    vec3 N = normalize(vWorldNormal);
    if (uDoubleSided > 0.5 && !gl_FrontFacing) {
        N = -N;
    }
    vec3 V = normalize(uCameraPos - vWorldPos);

    // Convert sRGB base color to linear space for physically accurate studio lighting
    vec3 albedoLinear = pow(max(uBaseColor.rgb, vec3(0.0)), vec3(2.2));
    float roughness = clamp(uMaterialParams.x, 0.06, 0.98);
    float metalness = clamp(uMaterialParams.y, 0.0, 1.0);
    float subsurface = clamp(uMaterialParams.z, 0.0, 0.6);

    vec3 F0 = mix(vec3(0.042), albedoLinear, metalness);

    // 1. Key Light: directional from (3.0, 5.5, 6.8) -> (3.0, 0.0, 0.0), intensity 590
    vec3 keyDir = normalize(vec3(0.0, 5.5, 6.8));
    vec3 keyRadiance = vec3(1.00, 0.98, 0.95) * 2.05;

    // 2. Fill Light: omni at (-2.5, -3.5, 5.5), intensity 210
    vec3 fillVec = vec3(-2.5, -3.5, 5.5) - vWorldPos;
    float fillDist = max(length(fillVec), 1.5);
    vec3 fillDir = fillVec / fillDist;
    float fillAtten = clamp(9.5 / (3.0 + 0.14 * fillDist * fillDist), 0.35, 1.15);
    vec3 fillRadiance = vec3(0.96, 0.98, 1.00) * (0.78 * fillAtten);

    // 3. Back Rim Light: directional from (2.5, 2.2, -6.5) -> (2.5, 0.0, 0.0), intensity 340
    vec3 rimDir = normalize(vec3(0.0, 2.2, -6.5));
    vec3 rimRadiance = vec3(1.00, 0.96, 0.90) * 1.18;

    vec3 Lo = vec3(0.0);
    Lo += evaluateLight(N, V, keyDir, keyRadiance, albedoLinear, roughness, metalness, subsurface, F0);
    Lo += evaluateLight(N, V, fillDir, fillRadiance, albedoLinear, roughness, metalness, subsurface, F0);
    Lo += evaluateLight(N, V, rimDir, rimRadiance, albedoLinear, roughness, metalness, subsurface, F0);

    // 4. Warm Daylight Hemisphere Ambient + Studio Environment Reflection (for chrome frets & gold Capo)
    float hemi = clamp(N.z * 0.35 + N.y * 0.35 + 0.55, 0.0, 1.0);
    vec3 ambientSky = vec3(0.99, 0.97, 0.94);
    vec3 ambientGround = vec3(0.84, 0.78, 0.70);
    vec3 ambientIrradiance = mix(ambientGround, ambientSky, hemi) * 0.44;

    vec3 F_amb = fresnelSchlick(max(dot(N, V), 0.0), F0);
    vec3 kD_amb = (vec3(1.0) - F_amb) * (1.0 - metalness);
    vec3 diffuseAmbient = kD_amb * albedoLinear * ambientIrradiance;

    vec3 R = reflect(-V, N);
    float studioSpecSky = pow(clamp(R.z * 0.55 + R.y * 0.45 + 0.40, 0.0, 1.0), mix(10.0, 1.5, roughness));
    vec3 envColor = mix(vec3(0.62, 0.58, 0.52), vec3(1.0, 0.98, 0.94), studioSpecSky);
    vec3 specularAmbient = F_amb * envColor * mix(0.58, 0.08, roughness);

    vec3 emissionLinear = pow(max(uEmission, vec3(0.0)), vec3(2.2)) * 1.35;
    vec3 colorLinear = Lo + diffuseAmbient + specularAmbient + emissionLinear;

    // Gentle Reinhard-ACES shoulder to prevent harsh clipping on chrome frets, gold capo & bright glow
    vec3 mapped = (colorLinear * (2.51 * colorLinear + 0.03))
                / max(colorLinear * (2.43 * colorLinear + 0.59) + 0.14, vec3(0.0001));
    vec3 colorSrgb = pow(clamp(mapped, 0.0, 1.0), vec3(1.0 / 2.2));

    fragColor = vec4(colorSrgb, uBaseColor.a);
}
""".trimIndent()

    fun buildProgram(vertexSource: String, fragmentSource: String): StudioProgramHandles {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vertexSource)
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fragmentSource)
        val program = GLES30.glCreateProgram()
        GLES30.glAttachShader(program, vs)
        GLES30.glAttachShader(program, fs)
        GLES30.glLinkProgram(program)

        val linkStatus = IntArray(1)
        GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linkStatus, 0)
        if (linkStatus[0] == 0) {
            val info = GLES30.glGetProgramInfoLog(program)
            Log.e(LOG_TAG, "GLSL link failure: $info")
            GLES30.glDeleteProgram(program)
            GLES30.glDeleteShader(vs)
            GLES30.glDeleteShader(fs)
            error("Failed to link OpenGL ES 3.0 program: $info")
        }

        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)

        return StudioProgramHandles(
            programId = program,
            uViewProjLoc = GLES30.glGetUniformLocation(program, "uViewProj"),
            uModelLoc = GLES30.glGetUniformLocation(program, "uModel"),
            uBoneMatricesLoc = GLES30.glGetUniformLocation(program, "uBoneMatrices[0]")
                .let { loc -> if (loc >= 0) loc else GLES30.glGetUniformLocation(program, "uBoneMatrices") },
            uCameraPosLoc = GLES30.glGetUniformLocation(program, "uCameraPos"),
            uBaseColorLoc = GLES30.glGetUniformLocation(program, "uBaseColor"),
            uMaterialParamsLoc = GLES30.glGetUniformLocation(program, "uMaterialParams"),
            uEmissionLoc = GLES30.glGetUniformLocation(program, "uEmission"),
            uDoubleSidedLoc = GLES30.glGetUniformLocation(program, "uDoubleSided")
        )
    }

    private fun compileShader(type: Int, source: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, source)
        GLES30.glCompileShader(shader)
        val status = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, status, 0)
        if (status[0] == 0) {
            val info = GLES30.glGetShaderInfoLog(shader)
            val kind = if (type == GLES30.GL_VERTEX_SHADER) "VERTEX" else "FRAGMENT"
            Log.e(LOG_TAG, "GLSL $kind compile failure: $info")
            GLES30.glDeleteShader(shader)
            error("Failed to compile OpenGL ES 3.0 $kind shader: $info")
        }
        return shader
    }
}
