// No Python or subprocess. Inputs have already passed the phone's explicit-intent guard.
#include <llama.h>
#include <memory>
#include <cstdlib>
#include <mutex>
#include <string>
#include <vector>
#include "Studio.h"

static std::mutex inference;

extern "C" int madar_qwen(const char *path, const char *command) {
  try {
    std::unique_lock<std::mutex> lock(inference, std::try_to_lock);
    if (!lock || !path || !command) return -1;
    std::string input(command);
    if (input.empty() || input.size() > 600 || input.find("<|") != std::string::npos) return -1;
    static std::once_flag once;
    std::call_once(once, [] {
#ifdef MADAR_TEST_CPU
      ggml_backend_load_all_from_path(std::getenv("MADAR_CPU_LIB"));
#endif
      llama_backend_init();
    });
    auto params = llama_model_default_params();
    params.n_gpu_layers = 0;
    using Model = std::unique_ptr<llama_model, decltype(&llama_model_free)>;
    Model model(llama_model_load_from_file(path,params),llama_model_free);
    if (!model) return -1;
    const auto *vocab = llama_model_get_vocab(model.get());
    const std::string prompt = "<|im_start|>system\nChoose warm for add warm light, dolly for move camera closer, warm_dolly for both. Decline unclear or negative requests. Return JSON only. /no_think<|im_end|>\n<|im_start|>user\n"+input+"<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";
    std::vector<llama_token> tokens(480);
    int n = llama_tokenize(vocab,prompt.data(),int(prompt.size()),tokens.data(),int(tokens.size()),true,true);
    if (n<=0 || n>480) return -1;
    auto cfg = llama_context_default_params();
    cfg.n_ctx = cfg.n_batch = 512;
    cfg.n_threads = cfg.n_threads_batch = 2;
    using Context = std::unique_ptr<llama_context, decltype(&llama_free)>;
    Context ctx(llama_init_from_model(model.get(),cfg),llama_free);
    if (!ctx) return -1;
    using Sampler = std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)>;
    Sampler chain(llama_sampler_chain_init(llama_sampler_chain_default_params()),llama_sampler_free);
    if (!chain) return -1;
    auto *grammar = llama_sampler_init_grammar(vocab,R"gbnf(root ::= "{\"action\":\"" ("warm" | "dolly" | "warm_dolly" | "decline") "\"}")gbnf","root");
    if (!grammar) return -1;
    llama_sampler_chain_add(chain.get(),grammar);
    llama_sampler_chain_add(chain.get(),llama_sampler_init_greedy());
    std::string result;
    for(int i=0;i<24;i++) {
      if(llama_decode(ctx.get(),llama_batch_get_one(tokens.data(),n))) return -1;
      auto token=llama_sampler_sample(chain.get(),ctx.get(),-1);
      if(llama_vocab_is_eog(vocab,token)) break;
      char piece[96];
      int count=llama_token_to_piece(vocab,token,piece,sizeof(piece),0,false);
      if(count<=0 || count>int(sizeof(piece))) return -1;
      result.append(piece,count);
      tokens[0]=token;
      n=1;
    }
    if(result==R"({"action":"warm"})") return 1;
    if(result==R"({"action":"dolly"})") return 2;
    if(result==R"({"action":"warm_dolly"})") return 3;
    return result==R"({"action":"decline"})" ? 0 : -1;
  } catch (...) { return -1; }
}
