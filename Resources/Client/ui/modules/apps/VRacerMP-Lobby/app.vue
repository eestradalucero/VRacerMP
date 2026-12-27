<!--
  VRacerMP lobby (REG-1 .. REG-6, Vracer look B-16): shown at a track's start area or while
  registered. Register is the red button, Start race the green one (the only green button).
  When several tracks share the start area, arrows beside the name pick the track (B-13). The
  mission's preview picture and description show under the name when the mission has them.
  Order (B-17): track, picture, description, status, race settings and racers, buttons, then
  the track's 10 best lap times (all cars; the record in green, our own row marked).
  At a drag strip (B-21) the same panel shows the strip, its queue and its top 10 instead; Lua
  sends that in "VRacerMPDragStrip" and never shows both at once.
  Lua sends what to show and what the player may do in the "VRacerMPLobby" event;
  buttons are sent back as actions to vracerMP_main.handleUiAction.
-->
<template>
  <div v-if="view.visible" class="vracermp-lobby">
    <div class="kicker">Registration</div>
    <div v-if="view.canChooseTrack" class="track-picker">
      <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('chooseTrack', { delta: -1 })">&lsaquo;</BngButton>
      <div class="track-picker-name">
        <div class="track-name">{{ view.trackName }}</div>
        <div class="track-choice">{{ view.trackChoiceText }}</div>
      </div>
      <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('chooseTrack', { delta: 1 })">&rsaquo;</BngButton>
    </div>
    <div v-else class="track-name">{{ view.trackName }}</div>
    <img v-if="view.trackPreviewPath" class="track-preview" :src="view.trackPreviewPath" alt="" />
    <div v-if="view.trackDescription" class="track-description">{{ view.trackDescription }}</div>

    <div class="status">{{ view.statusText }}</div>
    <div v-if="view.ownerText" class="status">{{ view.ownerText }}</div>

    <div v-if="view.hasRace" class="settings">
      <div class="setting">
        <span class="label">Laps</span>
        <template v-if="view.canEditSettings && view.isClosedTrack">
          <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('changeLaps', { delta: -1 })">-</BngButton>
          <span class="setting-value">{{ view.laps }}</span>
          <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('changeLaps', { delta: 1 })">+</BngButton>
        </template>
        <span v-else class="setting-value">{{ view.laps }}</span>
      </div>
      <div class="setting">
        <span class="label">DNF after winner</span>
        <template v-if="view.canEditSettings">
          <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('changeDnfTimeout', { delta: -30 })">-</BngButton>
          <span class="setting-value">{{ view.dnfTimeoutText }}</span>
          <BngButton accent="custom_old" class="vr-secondary step" @click="sendAction('changeDnfTimeout', { delta: 30 })">+</BngButton>
        </template>
        <span v-else class="setting-value">{{ view.dnfTimeoutText }}</span>
      </div>
    </div>

    <div v-if="view.racers && view.racers.length" class="racers">
      <div v-for="racer in view.racers" :key="racer.position" class="racer" :class="{ me: racer.isMe }">
        <span class="racer-position">{{ racer.position }}</span>
        <span class="racer-name">{{ racer.name }}</span>
        <span v-if="racer.isOwner" class="label">owner</span>
      </div>
    </div>

    <div v-if="view.isRegistrationOpen" class="buttons">
      <BngButton v-if="view.canRegister" accent="custom_old" class="vr-primary" @click="sendAction('register')">Register</BngButton>
      <BngButton v-if="view.isRegistered" accent="custom_old" class="vr-secondary" @click="sendAction('unregister')">Unregister</BngButton>
      <BngButton v-if="view.isOwner" accent="custom_old" class="vr-go" @click="sendAction('startRace')">Start race</BngButton>
    </div>

    <div class="top-lap-times">
      <div class="label">Top 10 &middot; all cars</div>
      <template v-if="view.hasTopLapTimes">
        <div v-for="row in view.topLapTimes" :key="row.place" class="top-lap-time" :class="{ me: row.isMe }">
          <span class="top-place">{{ row.place }}</span>
          <span class="top-name">{{ row.name }}</span>
          <span class="top-model">{{ row.model }}</span>
          <span class="top-time" :class="{ record: row.isRecord }">{{ row.time }}</span>
        </div>
      </template>
      <div v-else class="status">No laps on this track yet.</div>
    </div>
  </div>

  <div v-else-if="strip.visible" class="vracermp-lobby">
    <div class="kicker">Drag strip</div>
    <div class="track-name">{{ strip.stripName }}</div>

    <div v-if="strip.headline" class="headline">
      <span class="headline-text" :class="{ go: strip.headline.isGreen }">{{ strip.headline.text }}</span>
      <span v-if="strip.headline.clock" class="headline-clock">{{ strip.headline.clock }}</span>
    </div>
    <div v-if="strip.statusText" class="status">{{ strip.statusText }}</div>

    <div v-if="strip.runNow" class="racers">
      <div class="label">Racing now</div>
      <div class="racer">
        <span class="racer-name">{{ strip.runNow.first }} <span class="run-link">{{ strip.runNow.link }}</span> {{ strip.runNow.second }}</span>
      </div>
    </div>
    <div v-if="strip.hasQueue" class="racers">
      <div class="label">Queue</div>
      <div v-for="run in strip.queue" :key="run.number" class="racer" :class="{ me: run.isMe }">
        <span class="racer-position">{{ run.number }}</span>
        <span class="racer-name">{{ run.first }} <span class="run-link">{{ run.link }}</span> {{ run.second }}</span>
      </div>
    </div>

    <div class="buttons">
      <BngButton v-for="button in strip.buttons" :key="button.text" accent="custom_old" :class="buttonClasses[button.kind]"
        @click="sendAction(button.action)">{{ button.text }}</BngButton>
    </div>

    <div v-if="strip.showsTopTimes" class="top-lap-times">
      <div class="label">Top 10 &middot; quarter mile</div>
      <template v-if="strip.hasTopTimes">
        <div v-for="row in strip.topTimes" :key="row.place" class="top-lap-time" :class="{ me: row.isMe }">
          <span class="top-place">{{ row.place }}</span>
          <span class="top-name">{{ row.name }}</span>
          <span class="top-model">{{ row.model }}</span>
          <span class="top-time" :class="{ record: row.isRecord }">{{ row.time }}</span>
        </div>
      </template>
      <div v-else class="status">No times on this strip yet.</div>
    </div>
  </div>
</template>

<script setup>
import { onMounted, ref } from "vue"
import { useBridge } from "@/bridge"
import { useEvents } from "@/services/events"
import { BngButton } from "@/common/components/base"

const { api } = useBridge()
const events = useEvents()
const view = ref({ visible: false })
const strip = ref({ visible: false })
const buttonClasses = { primary: "vr-primary", secondary: "vr-secondary", go: "vr-go" }

events.on("VRacerMPLobby", (data) => {
  view.value = data || { visible: false }
})

events.on("VRacerMPDragStrip", (data) => {
  strip.value = data || { visible: false }
})

function sendAction(action, details = {}) {
  const payload = api.serializeToLua({ ...details, action })
  api.engineLua(`if vracerMP_main then vracerMP_main.handleUiAction(${payload}) end`)
}

onMounted(() => sendAction("refresh"))
</script>

<style scoped lang="scss">
@use "../VRacerMP-Theme/vracerTheme.scss" as *; // pasted in by tools/build.ps1 (B-16)

.vracermp-lobby {
  @include clickable-panel;
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  gap: 0.5em;
  padding: 0.7em 0.8em;
  overflow-y: auto;

  // The panel scrolls when the top lap times do not fit; nothing is squeezed instead.
  > * {
    flex-shrink: 0;
  }
}

.kicker,
.label {
  @include label;
}

.track-name {
  @include display;
  font-size: 1.4em;
}

.track-picker {
  display: flex;
  align-items: center;
  gap: 0.4em;
}

.track-picker-name {
  flex: 1;
  min-width: 0;
  text-align: center;
}

.track-choice,
.status,
.track-description {
  font-size: 0.85em;
  color: $silver;
}

.track-description {
  line-height: 1.4;
}

.track-preview {
  width: 100%;
  aspect-ratio: 16 / 9;
  object-fit: cover;
  border-radius: $radius;
}

.settings {
  display: flex;
  flex-direction: column;
}

.setting {
  display: flex;
  align-items: center;
  gap: 0.4em;
  padding: 0.25em 0;
  border-top: 1px solid $hud-line;

  &:last-child {
    border-bottom: 1px solid $hud-line;
  }

  .label {
    flex: 1;
  }
}

.setting-value {
  @include data;
  min-width: 4.5em;
  text-align: center;
}

.step {
  min-width: 2em;
  margin: 0;
}

.racers {
  display: flex;
  flex-direction: column;
  gap: 0.15em;
}

.racer {
  display: flex;
  align-items: baseline;
  gap: 0.6em;
  padding: 0.15em 0.4em;

  &.me {
    background: $hud-row;
    box-shadow: inset 3px 0 0 $red;
  }
}

.racer-position {
  @include display;
  min-width: 1.2em;
}

.racer-name {
  flex: 1;
}

.run-link {
  font-size: 0.85em;
  color: $silver;
}

.headline {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.6em;
  padding: 0.5em 0;
  border-top: 1px solid $hud-line;
  border-bottom: 1px solid $hud-line;
}

.headline-text {
  @include display;
  font-size: 1.55em;

  &.go {
    color: $green;
  }
}

.headline-clock {
  @include data;
  font-size: 1.7em;
  line-height: 1;
}

.buttons {
  display: flex;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 0.4em;
}

// Place, name, car, time; the columns line up across rows. Spacing is padding, not a column
// gap, so our own row's background reads as one band.
.top-lap-times {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto auto;
  row-gap: 0.1em;
  padding-top: 0.4em;
  border-top: 1px solid $hud-line;

  > .label,
  > .status {
    grid-column: 1 / -1;
  }
}

.top-lap-time {
  display: contents;
}

.top-lap-time > span {
  padding: 0.1em 0.3em;
}

.top-lap-time.me > span {
  background: $hud-row;
}

.top-lap-time.me > .top-place {
  box-shadow: inset 3px 0 0 $red;
}

.top-place {
  @include display;
  min-width: 1.2em;
}

.top-name {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.top-model {
  font-size: 0.85em;
  color: $silver;
}

.top-time {
  @include data;
  text-align: right;

  &.record {
    color: $green;
  }
}

.vr-primary {
  @include button-primary;
}

.vr-secondary {
  @include button-secondary;
}

.vr-go {
  @include button-go;
}
</style>
