module DocsHelper
  # A page on the help site, given its path there, such as "getting-started/importing-members". With no path, the
  # site's home page. Pages end in a slash, as the site serves them.
  def docs_url(path = nil)
    base = ::EdifyConfig.docs_url
    return "#{base}/" if path.blank?

    "#{base}/#{path.delete_prefix('/').delete_suffix('/')}/"
  end

  # Opens in a new tab, so a leader halfway through a form keeps it.
  def link_to_docs(text, path = nil, options = {})
    link_to text, docs_url(path), { target: "_blank", rel: "noopener" }.merge(options)
  end
end
