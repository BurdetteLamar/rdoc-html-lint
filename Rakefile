# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"

Minitest::TestTask.create

desc 'Run rdoc to refresh HTML test fixtures.'
task :rdoc do
  source_dirpath = 'test/ruby'
  destin_dirpath = 'test/html'
  sh "rm -fr #{destin_dirpath}"
  sh "rdoc --op #{destin_dirpath} #{source_dirpath}"
end

task default: %i[test]
