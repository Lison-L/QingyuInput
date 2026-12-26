#include "RimeBridge.h"

#include <rime_api.h>
#include <stdlib.h>
#include <string.h>

static RimeApi *g_rime = NULL;

static char *qy_strdup(const char *value) {
  return value ? strdup(value) : strdup("");
}

const char *qy_rime_version(void) {
  return g_rime && g_rime->get_version ? g_rime->get_version() : "unavailable";
}

int qy_rime_initialize(const char *shared_data_dir, const char *user_data_dir,
                       const char *log_dir) {
  if (g_rime) return 1;
  g_rime = rime_get_api();
  if (!g_rime || !g_rime->initialize || !g_rime->create_session) return 0;

  RimeTraits traits = {0};
  RIME_STRUCT_INIT(RimeTraits, traits);
  traits.shared_data_dir = shared_data_dir;
  traits.user_data_dir = user_data_dir;
  traits.log_dir = log_dir;
  traits.distribution_name = "Qingyu Input";
  traits.distribution_code_name = "qingyu";
  traits.distribution_version = "0.1.0";
  traits.app_name = "rime.qingyu";
  traits.min_log_level = 2;
  static const char *modules[] = {"lua", "octagram", NULL};
  traits.modules = modules;

  g_rime->setup(&traits);
  g_rime->initialize(NULL);
  return 1;
}

void qy_rime_finalize(void) {
  if (g_rime && g_rime->finalize) g_rime->finalize();
  g_rime = NULL;
}

int qy_rime_start_maintenance(int full_check) {
  if (!g_rime || !g_rime->start_maintenance) return 0;
  return g_rime->start_maintenance(full_check) ? 1 : 0;
}

void qy_rime_join_maintenance(void) {
  if (g_rime && g_rime->join_maintenance_thread) g_rime->join_maintenance_thread();
}

int qy_rime_is_maintenance(void) {
  return (g_rime && g_rime->is_maintenance_mode && g_rime->is_maintenance_mode()) ? 1 : 0;
}

uint64_t qy_rime_create_session(void) {
  if (!g_rime || !g_rime->create_session) return 0;
  return (uint64_t)g_rime->create_session();
}

void qy_rime_destroy_session(uint64_t session_id) {
  if (g_rime && g_rime->destroy_session && session_id) {
    g_rime->destroy_session((RimeSessionId)session_id);
  }
}

int qy_rime_process_key(uint64_t session_id, int keycode, int mask) {
  if (!g_rime || !g_rime->process_key) return 0;
  return g_rime->process_key((RimeSessionId)session_id, keycode, mask) ? 1 : 0;
}

int qy_rime_select_candidate(uint64_t session_id, size_t index) {
  if (!g_rime || !g_rime->select_candidate) return 0;
  return g_rime->select_candidate((RimeSessionId)session_id, index) ? 1 : 0;
}

void qy_rime_clear_composition(uint64_t session_id) {
  if (g_rime && g_rime->clear_composition && session_id) {
    g_rime->clear_composition((RimeSessionId)session_id);
  }
}

void qy_rime_set_option(uint64_t session_id, const char *name, int value) {
  if (g_rime && g_rime->set_option && name) {
    g_rime->set_option((RimeSessionId)session_id, name, value ? True : False);
  }
}

void qy_rime_free_context(QYRimeContext *ctx) {
  if (!ctx) return;
  free(ctx->preedit);
  free(ctx->commit_preview);
  free(ctx->raw_input);
  if (ctx->candidates) {
    for (int i = 0; i < ctx->candidate_count; ++i) free(ctx->candidates[i]);
    free(ctx->candidates);
  }
  if (ctx->comments) {
    for (int i = 0; i < ctx->candidate_count; ++i) free(ctx->comments[i]);
    free(ctx->comments);
  }
  memset(ctx, 0, sizeof(*ctx));
}

int qy_rime_get_context(uint64_t session_id, QYRimeContext *out) {
  if (!g_rime || !g_rime->get_context || !out) return 0;
  memset(out, 0, sizeof(*out));

  RimeContext ctx = {0};
  RIME_STRUCT_INIT(RimeContext, ctx);
  if (!g_rime->get_context((RimeSessionId)session_id, &ctx)) return 0;

  out->preedit = qy_strdup(ctx.composition.preedit);
  out->commit_preview = qy_strdup(ctx.commit_text_preview);
  out->cursor_pos = ctx.composition.cursor_pos;
  out->page_no = ctx.menu.page_no;
  out->page_size = ctx.menu.page_size;
  out->highlighted = ctx.menu.highlighted_candidate_index;
  out->is_last_page = ctx.menu.is_last_page ? 1 : 0;
  if (g_rime->get_input) {
    const char *raw = g_rime->get_input((RimeSessionId)session_id);
    out->raw_input = qy_strdup(raw);
  } else {
    out->raw_input = strdup("");
  }

  // The menu only carries the current page. The iterator exposes the whole
  // ordered list so the personal reranker can promote candidates across pages.
  enum { QY_MAX_CANDIDATES = 240 };
  char **texts = calloc(QY_MAX_CANDIDATES, sizeof(char *));
  char **comments = calloc(QY_MAX_CANDIDATES, sizeof(char *));
  int count = 0;
  RimeCandidateListIterator it = {0};
  if (texts && comments && g_rime->candidate_list_begin &&
      g_rime->candidate_list_begin((RimeSessionId)session_id, &it)) {
    while (count < QY_MAX_CANDIDATES && g_rime->candidate_list_next(&it)) {
      texts[count] = qy_strdup(it.candidate.text);
      comments[count] = qy_strdup(it.candidate.comment);
      ++count;
    }
    if (g_rime->candidate_list_end) g_rime->candidate_list_end(&it);
  }

  if (count == 0 && ctx.menu.num_candidates > 0) {
    for (int i = 0; i < ctx.menu.num_candidates && i < QY_MAX_CANDIDATES; ++i) {
      texts[i] = qy_strdup(ctx.menu.candidates[i].text);
      comments[i] = qy_strdup(ctx.menu.candidates[i].comment);
      ++count;
    }
  }
  out->candidates = texts;
  out->comments = comments;
  out->candidate_count = count;
  g_rime->free_context(&ctx);
  return 1;
}

int qy_rime_take_commit(uint64_t session_id, char **out_text) {
  if (!g_rime || !g_rime->get_commit || !out_text) return 0;
  *out_text = NULL;
  RimeCommit commit = {0};
  RIME_STRUCT_INIT(RimeCommit, commit);
  if (!g_rime->get_commit((RimeSessionId)session_id, &commit)) return 0;
  *out_text = qy_strdup(commit.text);
  g_rime->free_commit(&commit);
  return 1;
}

void qy_rime_free_string(char *text) {
  free(text);
}

