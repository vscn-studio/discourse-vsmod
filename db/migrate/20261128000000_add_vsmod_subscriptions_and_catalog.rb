# frozen_string_literal: true

class AddVsmodSubscriptionsAndCatalog < ActiveRecord::Migration[7.2]
  def change
    add_column :user_options,
               :vsmod_daily_email,
               :boolean,
               default: false,
               null: false

    create_table :discourse_vsmod_catalog_entries do |t|
      t.bigint :asset_id, null: false
      t.bigint :api_mod_id, null: false
      t.jsonb :payload, null: false, default: {}
      t.string :content_digest, null: false
      t.datetime :published_at
      t.boolean :date_checked, null: false, default: false
      t.boolean :active, null: false, default: true
      t.float :embedding, limit: 4, array: true
      t.string :embedding_key
      t.string :embedding_digest
      t.timestamps
    end
    add_index :discourse_vsmod_catalog_entries, :asset_id, unique: true
    add_index :discourse_vsmod_catalog_entries, :published_at

    create_table :discourse_vsmod_translations do |t|
      t.string :source_digest, null: false
      t.string :locale, null: false
      t.text :translated_text, null: false
      t.timestamps
    end
    add_index :discourse_vsmod_translations,
              %i[source_digest locale],
              unique: true

    create_table :discourse_vsmod_subscriptions do |t|
      t.bigint :user_id, null: false
      t.bigint :project_id, null: false
      t.integer :level, null: false, default: 1
      t.datetime :followed_at, null: false
      t.timestamps
    end
    add_index :discourse_vsmod_subscriptions,
              %i[user_id project_id],
              unique: true
    add_index :discourse_vsmod_subscriptions, :project_id

    create_table :discourse_vsmod_deliveries do |t|
      t.bigint :user_id, null: false
      t.string :event_key, null: false
      t.bigint :project_id
      t.jsonb :payload, null: false, default: {}
      t.datetime :notification_sent_at
      t.datetime :email_sent_at
      t.datetime :completed_at
      t.datetime :next_attempt_at,
                 null: false,
                 default: -> { "CURRENT_TIMESTAMP" }
      t.timestamps
    end
    add_index :discourse_vsmod_deliveries, %i[user_id event_key], unique: true
    add_index :discourse_vsmod_deliveries, :completed_at
    add_index :discourse_vsmod_deliveries,
              :next_attempt_at,
              where: "completed_at IS NULL"
  end
end
