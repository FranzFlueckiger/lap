<template>
  <ModalDialog :title="t('merge_person.title')" @cancel="emit('cancel')">
    <p class="text-xs text-base-content/60">
      {{ t('merge_person.description', { count: sources.length }) }}
    </p>

    <div class="mt-2 flex items-center rounded-box border border-base-content/10 bg-base-100/40">
      <IconSearch class="ml-2 w-4 h-4 shrink-0 text-base-content/30" />
      <input
        v-model="search"
        type="text"
        :placeholder="t('merge_person.search')"
        class="w-full min-w-0 bg-transparent border-none focus:ring-0 px-2 py-1 text-sm placeholder-base-content/30 focus:outline-none"
      />
    </div>

    <div class="mt-2 flex-1 min-h-0 max-h-[50vh] overflow-y-auto rounded-box border border-base-content/10">
      <div v-if="isLoading" class="p-3 text-center text-xs text-base-content/40">
        {{ t('tooltip.loading') }}
      </div>
      <ul v-else>
        <li v-for="person in filteredPersons" :key="person.id">
          <button
            type="button"
            class="w-full flex items-center gap-2 px-2 py-1 text-left hover:bg-base-content/10"
            :class="selectedTargetId === person.id ? 'bg-primary/20' : ''"
            @click="selectedTargetId = person.id"
          >
            <div class="w-8 h-8 rounded-full overflow-hidden bg-base-300/70 ring-1 ring-base-content/5 shrink-0 flex items-center justify-center">
              <img
                v-if="person.thumbnail"
                :src="'data:image/jpeg;base64,' + person.thumbnail"
                class="w-full h-full object-cover"
              />
              <IconPerson v-else class="w-5 h-5 text-base-content/30" />
            </div>
            <span class="min-w-0 flex-1 overflow-hidden text-ellipsis whitespace-nowrap">
              {{ displayName(person) }}
            </span>
            <span v-if="sourceIds.has(person.id)" class="text-[10px] uppercase tracking-wide text-primary/80">
              {{ t('merge_person.source_badge') }}
            </span>
            <span v-if="person.count" class="text-xs text-base-content/40">
              {{ person.count.toLocaleString() }}
            </span>
            <IconChecked v-if="selectedTargetId === person.id" class="w-4 h-4 shrink-0 text-primary" />
          </button>
        </li>
      </ul>
    </div>

    <div class="mt-2 flex justify-end gap-4">
      <button type="button" class="t-button-default" @click="emit('cancel')">
        {{ t('msgbox.cancel') }}
      </button>
      <button
        type="button"
        class="t-button-primary"
        :disabled="selectedTargetId === null"
        @click="confirm"
      >
        {{ t('merge_person.confirm') }}
      </button>
    </div>
  </ModalDialog>
</template>

<script setup lang="ts">
import { ref, computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { getPersons } from '@/common/api';
import ModalDialog from '@/components/ModalDialog.vue';
import { IconChecked, IconPerson, IconSearch } from '@/common/icons';

const props = defineProps<{
  sources: any[];
}>();

const emit = defineEmits<{
  (e: 'confirm', targetId: number): void;
  (e: 'cancel'): void;
}>();

const { t } = useI18n();

const persons = ref<any[]>([]);
const search = ref('');
const isLoading = ref(true);
const selectedTargetId = ref<number | null>(null);

const sourceIds = computed(() => new Set(props.sources.map(person => person.id)));

const displayName = (person: any) => person?.name || t('menu.person.unnamed');

const filteredPersons = computed(() => {
  const query = search.value.trim().toLowerCase();
  const list = query
    ? persons.value.filter(person => displayName(person).toLowerCase().includes(query))
    : persons.value;
  // Keep the selected sources visible at the top so the target is easy to pick.
  return [...list].sort((a, b) => {
    const aSource = sourceIds.value.has(a.id) ? 0 : 1;
    const bSource = sourceIds.value.has(b.id) ? 0 : 1;
    return aSource - bSource;
  });
});

onMounted(async () => {
  const all = await getPersons(0);
  persons.value = all && all.length > 0 ? all : [...props.sources];

  if (props.sources.length >= 2) {
    selectedTargetId.value = props.sources[0].id;
  } else {
    const alternative = persons.value.find(person => !sourceIds.value.has(person.id));
    selectedTargetId.value = alternative?.id ?? props.sources[0]?.id ?? null;
  }

  isLoading.value = false;
});

function confirm() {
  if (selectedTargetId.value !== null) {
    emit('confirm', selectedTargetId.value);
  }
}
</script>
