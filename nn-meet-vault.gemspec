# frozen_string_literal: true

version = File.read(File.expand_path("VERSION", __dir__), encoding: "UTF-8").strip

Gem::Specification.new do |spec|
  spec.name = "nn-meet-vault"
  spec.version = version
  spec.authors = ["Roberto Santelices"]
  spec.summary = "Archive Google Meet transcripts as Obsidian-ready Markdown"
  spec.description = "A local CLI that imports official Google Meet transcripts into a Markdown vault."
  spec.homepage = "https://github.com/robertosante/nn-meet-vault"
  spec.license = "Apache-2.0"
  spec.required_ruby_version = ">= 3.2"

  spec.files = Dir["bin/*", "lib/**/*.rb", "VERSION", "README.md", "CHANGELOG.md", "LICENSE"]
  spec.bindir = "bin"
  spec.executables = ["meet-vault"]
  spec.require_paths = ["lib"]

  spec.add_dependency "googleauth", ">= 1.11", "< 2"
  spec.add_development_dependency "minitest", ">= 5.20", "< 7"
  spec.add_development_dependency "rake", ">= 13", "< 14"
end
