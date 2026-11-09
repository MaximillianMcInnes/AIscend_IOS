import os
import base64
from typing import List
from openai import OpenAI

client = OpenAI(api_key=os.getenv("OPENAI_API_KEY"))


BASE_BEST_VERSION_PROMPT = """
Create a photorealistic "Peak Potential" optimisation render from the uploaded portrait.

IMPORTANT IDENTITY RULES:
Preserve identity, ethnicity, age, facial essence, and recognisability. This must remain the same person. Do not create a different face. Every modification should appear biologically plausible and naturally developed through ideal genetics, health, grooming, body composition, lighting, and maturation.

BACKGROUND & PRESENTATION:
- Isolate the subject on a clean white studio background.
- Use a front-facing neutral pose where possible.
- Use symmetrical luxury editorial lighting.
- Render ultra-high-detail realistic skin.
- Avoid AI artefacts, over-sharpening, plastic skin, or uncanny features.

GLOBAL OBJECTIVE:
Optimise the face toward realistic facial harmony while preserving the person's identity. The result should look like the same person at their maximum realistic aesthetic potential.

FACIAL PROPORTIONS:
- Improve facial harmony.
- Improve facial thirds toward approximately equal proportions where realistic.
- Optimise facial fifths subtly.
- Improve symmetry while preserving natural human variation.
- Target a facial width-to-height ratio around 1.35 to 1.45 only where anatomically plausible.
- Improve balance between the upper, mid, and lower face.

MIDFACE & CHEEKBONES:
- Moderately improve zygomatic width.
- Create higher-set cheekbone definition.
- Improve cheekbone projection and ogee curve.
- Add subtle subzygomatic definition without extreme hollowing.
- Improve midface support and cheekbone-to-jaw transition.

JAW & LOWER THIRD:
- Improve mandibular definition.
- Slightly improve bigonial width where realistic.
- Improve jawline sharpness.
- Improve gonial angle visibility.
- Strengthen chin projection, width, and forward support naturally.
- Improve chin-neck transition.
- Maintain harmony with cheekbone width.

EYES:
- Preserve the original eye colour.
- Slightly improve iris clarity and natural brightness.
- Improve scleral clarity naturally.
- Improve orbital support and eye area aesthetics.
- Target neutral to mildly positive canthal tilt only.
- Maximum canthal tilt adjustment: +2° to +4° only.
- Do not enlarge the eyes unrealistically.

EYEBROWS:
- Slightly improve density and definition.
- Improve brow positioning and lateral support.
- Preserve masculine characteristics where applicable.
- Avoid exaggerated grooming.

NOSE:
- Preserve identity.
- Improve proportional harmony subtly.
- Refine asymmetries without making it look surgically altered.

LIPS:
- Improve vermilion definition and hydration.
- Maintain natural proportions.
- Preserve the person's real lip shape.

SKIN:
- Improve skin clarity, redness, pigmentation irregularities, and texture.
- Maintain visible pores and natural realism.
- Improve healthy collagen appearance.
- Add a subtle healthy complexion if skin appears excessively pale.

HAIR:
- Improve density, texture, volume, and natural shine.
- Enhance hairstyle structure.
- Maintain a realistic hairline and age-appropriate appearance.

BODY COMPOSITION SIMULATION:
- If appropriate, simulate a leaner 8–12% body-fat facial appearance.
- Reveal underlying bone structure while maintaining a healthy appearance.

REALISM CONSTRAINTS:
- No surgery-like transformation.
- No celebrity face swap.
- No direct copying of public figures or models.
- No exaggerated model features.
- No artificial perfection.
- No extreme hollow cheeks.
- No unrealistic jaw expansion.
- No unrealistic eye enlargement.

FINAL RESULT:
The viewer should immediately recognise the same individual, but appearing healthier, sharper, better groomed, more photogenic, and more aesthetically refined.
"""


def _format_list(title: str, items: List[str]) -> str:
    cleaned = [item.strip() for item in items if isinstance(item, str) and item.strip()]

    if not cleaned:
        return f"{title}: None specified. Use balanced, natural facial optimisation."

    bullet_points = "\n".join(f"- {item}" for item in cleaned)
    return f"{title}:\n{bullet_points}"


def build_best_version_prompt(
    user_improvements: List[str],
    user_goals: List[str],
    user_lookmodels: List[str]
) -> str:
    improvements_section = _format_list(
        "USER REQUESTED IMPROVEMENTS",
        user_improvements
    )

    goals_section = _format_list(
        "USER GOALS",
        user_goals
    )

    lookmodels_section = _format_list(
        "USER LOOKMODEL REFERENCES",
        user_lookmodels
    )

    return f"""
{BASE_BEST_VERSION_PROMPT}

{improvements_section}

{goals_section}

{lookmodels_section}

LOOKMODEL HANDLING RULES:
If the user provides lookmodel names such as David Gandy, Jordan Barrett, Francisco Lachowski, or similar, use them only as broad aesthetic inspiration for styling, grooming, lighting, facial harmony, leanness, bone-structure emphasis, and editorial presentation.
Do not copy the lookmodel's exact identity, do not replace the user's face with the lookmodel's face, and do not make the image look like a celebrity face swap. The output must remain the original person.

Apply the user's requested improvements and goals only where they are realistic, harmonious, and identity-preserving.
"""


def create_best_version_image(
    input_path: str,
    output_path: str,
    user_improvements: List[str],
    user_goals: List[str],
    user_lookmodels: List[str]
) -> str:
    prompt = build_best_version_prompt(
        user_improvements=user_improvements,
        user_goals=user_goals,
        user_lookmodels=user_lookmodels
    )

    with open(input_path, "rb") as image_file:
        result = client.images.edit(
            model="gpt-image-2",
            image=image_file,
            prompt=prompt,
            size="1536x2048",
            quality="high"
        )

    image_base64 = result.data[0].b64_json
    image_bytes = base64.b64decode(image_base64)

    with open(output_path, "wb") as file:
        file.write(image_bytes)

    return output_path
