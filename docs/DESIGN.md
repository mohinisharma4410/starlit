# Starlit design system: "Moonlit garden"

![The new look](design_preview.png)

**The idea:** the app is a garden by day (cream paper, blush petals, sage leaves). Anything about *the stars* turns to night sky: your star chart and the "It's a match" reveal. Fraunces is the voice, DM Sans does the work, and a four-point **sparkle** is the one motif, used sparingly.

## Colour (lib/app/theme/app_colors.dart)

| Token | Hex | Use |
|---|---|---|
| cream | #FEFAF3 | page background |
| paper | #FFFDF9 | cards, sheets, nav bar |
| blush / blushDeep | #F6E2E9 / #EDC7D4 | tags, selected nav, glows |
| sage / sageMist / sageDeep | #B8CFB3 / #E7EFE3 / #84A282 | selected chips, quiet fills, rings |
| petal | #D99AB0 | decoration only (sparkles, quote marks) |
| forest | #4F6E4D | primary buttons, my chat bubbles |
| rose | #9C4D6A | Like, hearts, eyebrows, unread |
| ink / inkMuted | #2E3A2D / #6B6F68 | text |
| nightSky → nightSkyHigh | #1F2D24 → #34503D | star moments only |

Shadows are ink-tinted (`AppColors.shadow()`), never grey.

## Type

Fraunces 600/700 for display, headline and title (tight negative tracking). DM Sans for body, labels and buttons. Eyebrows are DM Sans 700, 11 px, uppercase, 1.6 letter-spacing, rose, with a sparkle.

## Shape & spacing

- Cards are 28 px (feed 30), tiles 20, fields 18, and buttons and tags are pills.
- Page margin is 20; gaps are 4/8/12/16/24/32 (`Gap`).

## Building blocks (lib/shared/widgets/decor.dart)

| Widget | What it is |
|---|---|
| `StarlitBackdrop` | Cream with a blush glow top-left, a sage glow bottom-right and a few sparkles. Behind every main tab, login and onboarding |
| `ScreenHeader` + `Eyebrow` | Every tab's top: a sparkle eyebrow, a Fraunces title and a muted line |
| `SoftCard` | A raised paper card: hairline edge and a two-layer soft shadow |
| `PillTag` | Rounded tags for distance, vibe, shared interests and fit |
| `AuraPortrait` / `PersonAvatar` | People without photos get a unique gradient "aura" with their initial (same person, same aura). An optional rose→sage ring marks new matches |
| `StarEmblem` | The ring-and-sparkle mark (login, the stars card) |
| `Sparkle`, `SparkleField` | The motif |

## Rules

- Night sky appears only for star moments. Everything else is daylight.
- One rose action per screen (Like, unread, the eyebrow).
- Feed cards lead with the person: a full-bleed portrait, their name on a dark scrim, and the match ring in a paper disc.
- Motion is purposeful and respects "reduce motion": the ring fills, cards slide off, the match reveal glides in.
