# Scout's error reports carry the request's parameters and address, but hide a parameter only when its name is exactly
# one of filter_parameters, so a partial name such as :passw or a regular expression hides nothing. This filters the
# parameters as Rails does for the logs, and leaves the query string out of the addresses.
module ScoutErrorFiltering
  private

  def clean_params(params)
    return if params.nil?

    super(::ActiveSupport::ParameterFilter.new(::Rails.application.config.filter_parameters).filter(params))
  end

  def rack_request_url(env)
    super.sub(/\?.*/m, "")
  end

  def env_captured(env)
    super.tap { |captured| captured["HTTP_REFERER"] &&= captured["HTTP_REFERER"].sub(/\?.*/m, "") }
  end
end

ScoutApm::ErrorService::ErrorRecord.prepend(ScoutErrorFiltering)
