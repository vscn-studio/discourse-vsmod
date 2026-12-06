# frozen_string_literal: true

DiscourseVsmod::Engine.routes.draw do
  get "/" => "catalog#index"
  get "/mods" => "catalog#mods"
  get "/filters" => "catalog#filters"
  get "/tag" => "catalog#tag"
  get "/search-results" => "catalog#search_results"
  get "/authors" => "catalog#authors"
  get "/modpacks" => "modpacks#index"
  get "/modpacks/authors" => "modpacks#authors"
  post "/modpacks/import" => "modpacks#import"
  post "/modpacks/uploads" => "modpacks#upload"
  get "/modpacks/:topic_id/resources/:upload_id" => "modpacks#resource",
      :constraints => {
        topic_id: /\d+/,
        upload_id: /\d+/
      }
  get "/modpacks/mods" => "modpacks#mods"
  get "/modpacks/mods/details" => "modpacks#details"
  get "/modpacks/mods/:asset_id/releases" => "modpacks#releases",
      :constraints => {
        asset_id: /\d+/
      }
  get "/modpacks/:topic_id/manifest" => "modpacks#manifest",
      :constraints => {
        topic_id: /\d+/
      }
  get "/modpacks/:topic_id/contents" => "modpacks#contents",
      :constraints => {
        topic_id: /\d+/
      }
  get "/modpacks/:topic_id/download" => "modpacks#download",
      :constraints => {
        topic_id: /\d+/
      }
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
  post "/projects/:asset_id/translation" => "catalog#translate",
       :constraints => {
         asset_id: /\d+/
       }
end

Discourse::Application.routes.append do
  mount ::DiscourseVsmod::Engine, at: "/moddb"
end
