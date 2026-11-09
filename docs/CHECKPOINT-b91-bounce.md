# b91 Bounce handling and feedback

Bounce now lets a released stick brake horizontal movement in the air. A held
direction also redirects trampoline/contact momentum sooner, with a bounded
28 m/s² steering rate. This is confined to the Bounce loadout; gravity, launch
height, the 3.3 m padded contact reach, score attribution, control ownership and
return protection are unchanged.

An actual capsule/input comparison starts at 10.5 m/s. After 0.4 seconds of
released input, the previous behavior still travels at 10.5 m/s and covers
4.20 m; the revised behavior reaches zero and covers 1.88 m. Both runs have the
same vertical velocity. During a reversal, the revised capsule has redirected
3.3 m/s more of its horizontal velocity after 0.3 seconds. These are controlled
movement checks, not frame-rate measurements or human playtest results.

The existing authored impact and fall sounds now use listener-centered pooled
voices. Their previous positions below the elevated shared camera attenuated
already quiet clips. Impact receives a 3 dB trim and fall 6 dB, still subject to
the existing peak limiter, sound settings and finite four-voice 2D pool. Their
0.217 s and 0.417 s clips remain distinct. Authoritative counters coalesce a
frame's contacts, and impact/fall take precedence over a simultaneous landing.
Voluntary Return does not play the fall sound. Automated checks verify actual
pool selection, clip length, levels, deduplication and the voice bound; no human
listening result is claimed.

`bounce_impact.gd` owns three reusable bursts with eighteen meshes total. Actual
contact provides its position and direction. A confirmed fall leaves a brief
downward team-colored plume at the edge while the player immediately returns.
Reduced Motion uses a stationary fading ring. The helper stops processing when
idle and is freed with the round. There are no particles, lights, extra rigs or
colliders.

Crossing below the trampoline while falling loosens the existing physical
ragdoll once. The reliable presentation effect changes neither capsule motion
nor control and awards no points. Both owner and remote replica clear the fall
pose on return; the existing protected return and round reset remain in charge
of gameplay. A deliberate air hop can still recover before the fall threshold.

Validation:

- `check_b91_bounce`: 63 checks pass, including existing controlled scoring,
  ties, shield/team/pause/teleport guards, swept contacts, immediate rescue,
  live eleven-body rig, real air-control inputs, bounded visuals/audio,
  Reduced Motion, remote ownership and teardown.
- `check_b90_bounce`: the 3.3 m reach regression passes.
- `check_b91_bounce_net.py`: both the existing two-peer contact/authority suite
  and the new reliable fall/return suite pass. The new check disables automatic
  local pose detection so its visual assertions require the real host RPC.
- Controller/session work in the same pass has 26 lifecycle/isolation checks
  and 14 Quick Party checks passing. Stable seat/device/appearance records are
  suspended at the title and restored on Party entry; explicit Story entry
  discards suspended Party riders. Delayed Story save/reward callbacks cannot
  overwrite a Party outfit.

Raw movement evidence is `build/checks/b91-bounce.json`; network logs and the
result index are under `build/b91/bounce/network/`. Source identities are in
`build/b91/bounce/source-identity.json`. Native final-pack Deck measurements and
images are recorded separately after the final pack handoff.
