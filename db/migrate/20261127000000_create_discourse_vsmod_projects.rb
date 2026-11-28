# frozen_string_literal: true

class CreateDiscourseVsmodProjects < ActiveRecord::Migration[7.2]
  def change
    create_table :discourse_vsmod_projects do |t|
      t.bigint :asset_id, null: false
      t.bigint :api_mod_id, null: false
      # Keep the association after topic deletion so visiting a card cannot recreate it.
      t.bigint :topic_id, null: false
      t.jsonb :snapshot, null: false, default: {}
      t.string :content_digest, null: false
      t.boolean :source_available, null: false, default: true
      t.datetime :synced_at
      t.datetime :next_sync_at, null: false
      t.text :last_error
      t.timestamps
    end

    add_index :discourse_vsmod_projects, :asset_id, unique: true
    add_index :discourse_vsmod_projects, :topic_id, unique: true
    add_index :discourse_vsmod_projects, :next_sync_at
  end
end
