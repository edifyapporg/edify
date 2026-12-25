# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :_key,
  :birthdate,
  :certificate,
  # OAuth (#323): the authorization code, matched exactly so names like zip_code still log, and the PKCE verifier.
  /\Acode\z/,
  :code_verifier,
  :crypt,
  :data_string,
  :otp,
  # MCP tool arguments (the JSON-RPC body's params.arguments), which can hold member names, talk topics and purposes.
  # The [mcp] log line records each call deliberately; see dev/api.md. Matched by its whole path, so other
  # parameters, and the arguments of queued jobs, are left alone.
  /\Aparams\.arguments\z/,
  :passw,
  :phone_number,
  :salt,
  :secret,
  :ssn,
  :token,
  :username,
]

# Member information, which must never reach the logs. Each name is filtered with everything inside it, so a field added
# to a form later is filtered without anyone adding it here.
#
# - Forms: import_job (the pasted member list), meeting, member, note, talk and user. The API's JSON bodies are also
#   logged under some of these names.
# - Searches: q.
# - The names, topics and purposes that the API and the "last spoke" lookup take on their own.
#
# Only a name at the top level counts, so params.name, the tool an MCP request calls, is still logged. A query string's
# keys arrive as "q[name_cont]" or "q%5Bname_cont%5D". The "\\." makes Rails match against the whole path.
member_information = %w[
  import_job meeting member note talk user
  q
  name new_speaker purpose speaker topic
  chorister closing_prayer conductor opening_prayer organist presider scheduler songs
]
Rails.application.config.filter_parameters << /\A(?:#{member_information.join('|')})(?:\.|\[|%5B|\z)/i

# The OAuth authorization step redirects the browser to the client with the code in the query string. Log those
# redirects as [FILTERED] rather than with a code a log reader could redeem.
Rails.application.config.filter_redirect << /[?&]code=/
