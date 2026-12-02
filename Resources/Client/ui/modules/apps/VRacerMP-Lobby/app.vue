<!--
  VRacerMP lobby (REG-1 .. REG-6, Vracer look B-16): shown at a track's start area or while
  registered. Register is the red button, Start race the green one (the only green button).
  Also shows the track's server lap record (B-8). When several tracks share the start area,
  arrows beside the name pick the track (B-13). The mission's preview picture and description
  show under the name when the mission has them.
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

    <div v-if="view.serverRecord" class="record-plate">
      <span class="label">Server record</span>
      <span class="record-value"><span class="record-time">{{ view.serverRecord.time }}</span> {{ view.serverRecord.holder }}</span>
    </div>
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

events.on("VRacerMPLobby", (data) => {
  view.value = data || { visible: false }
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
  @include panel;
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  gap: 0.5em;
  padding: 0.7em 0.8em;
  overflow-y: auto;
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

// The record on a navy plate, its time in green.
.record-plate {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  gap: 0.6em;
  padding: 0.35em 0.6em;
  background: $navy;
  border-radius: $radius;
}

.record-value {
  @include data;
  color: $silver;
  font-weight: 500;
}

.record-time {
  @include data;
  color: $green;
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

.buttons {
  display: flex;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 0.4em;
  margin-top: auto;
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
