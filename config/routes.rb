# frozen_string_literal: true

DiscourseVsmod::Engine.routes.draw do
  get "/" => "catalog#index"
  get "/mods" => "catalog#mods"
  get "/filters" => "catalog#filters"
  get "/search-results" => "catalog#search_results"
  get "/authors" => "catalog#authors"
  put "/projects/:asset_id/subscription" => "subscriptions#update",
      :constraints => {
        asset_id: /\d+/
      }
  post "/admin/test-email" => "admin#test_email"
  get "/admin/test-email/:token" => "admin#test_status",
      :constraints => {
        token: /[a-f0-9]{32}/
      }
  post "/projects/:asset_id/topic" => "catalog#create_topic",
       :constraints => {
         asset_id: /\d+/
       }
end

Discourse::Application.routes.append do
  mount ::DiscourseVsmod::Engine, at: "/moddb"
end
