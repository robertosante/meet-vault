# frozen_string_literal: true

require_relative "test_helper"

class TokenStoreTest < Minitest::Test
  def test_stores_loads_and_deletes_tokens_with_private_permissions
    with_tmpdir do |directory|
      path = File.join(directory, "private", "token.json")
      store = MeetVault::TokenStore.new(path)

      store.store("default", "secret-token")
      assert_equal "secret-token", store.load("default")
      assert_equal 0o600, File.stat(path).mode & 0o777

      store.delete("default")
      assert_nil store.load("default")
    end
  end
end

