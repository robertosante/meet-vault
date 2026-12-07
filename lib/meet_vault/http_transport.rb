# frozen_string_literal: true

require "net/http"

module MeetVault
  class HTTPTransport
    Response = Struct.new(:status, :body, keyword_init: true)

    def get(uri, headers)
      request = Net::HTTP::Get.new(uri)
      headers.each { |key, value| request[key.to_s] = value }
      response = Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: uri.scheme == "https",
        open_timeout: 10,
        read_timeout: 30
      ) { |http| http.request(request) }
      Response.new(status: response.code.to_i, body: response.body.to_s)
    end
  end
end

