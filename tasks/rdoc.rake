if RUBY_VERSION < '1.9.3'
  require 'rake/rdoctask'
else
  require 'rdoc/task'
end

# RDOC TASK
Rake::RDocTask.new(:rdoc) do |t|
  t.rdoc_files = %w( README.md COPYING CHANGELOG ) +
                 `git ls-files -- lib`.split("\n")
  t.title = "Plan Possum API documentation"
  t.main = 'README.md'
  t.rdoc_dir = 'doc'
end
