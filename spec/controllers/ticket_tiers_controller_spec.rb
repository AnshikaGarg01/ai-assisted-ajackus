require "rails_helper"

RSpec.describe Api::V1::TicketTiersController, type: :request do
  let(:organizer) { create(:user, :organizer) }
  let(:other_organizer) { create(:user, :organizer) }
  let(:attendee) { create(:user) }
  let(:admin) { create(:user, :admin) }
  let(:event) { create(:event, user: organizer) }
  let(:other_event) { create(:event, user: other_organizer) }

  def auth_headers(user)
    token = user.generate_jwt
    { "Authorization" => "Bearer #{token}" }
  end

  def tier_create_params
    { ticket_tier: { name: "VIP", price: 99.99, quantity: 50 } }
  end

  describe "GET /api/v1/events/:event_id/ticket_tiers" do
    it "returns tiers without authentication" do
      create(:ticket_tier, event: event)

      get "/api/v1/events/#{event.id}/ticket_tiers"

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data.length).to eq(1)
      expect(data.first["name"]).to eq("General Admission")
    end
  end

  describe "POST /api/v1/events/:event_id/ticket_tiers" do
    it "returns forbidden for an attendee" do
      post "/api/v1/events/#{event.id}/ticket_tiers",
        params: tier_create_params,
        headers: auth_headers(attendee)

      expect(response).to have_http_status(:forbidden)
    end

    it "creates a tier when the organizer owns the event" do
      expect do
        post "/api/v1/events/#{event.id}/ticket_tiers",
          params: tier_create_params,
          headers: auth_headers(organizer)
      end.to change { event.reload.ticket_tiers.count }.by(1)

      expect(response).to have_http_status(:created)
    end

    it "returns forbidden when an organizer creates a tier on someone else's event" do
      post "/api/v1/events/#{other_event.id}/ticket_tiers",
        params: tier_create_params,
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
    end

    it "allows an admin to create a tier on any event" do
      expect do
        post "/api/v1/events/#{other_event.id}/ticket_tiers",
          params: tier_create_params,
          headers: auth_headers(admin)
      end.to change { other_event.reload.ticket_tiers.count }.by(1)

      expect(response).to have_http_status(:created)
    end
  end

  describe "PATCH /api/v1/events/:event_id/ticket_tiers/:id" do
    let(:tier) { create(:ticket_tier, event: event) }

    it "updates a tier when the organizer owns the event" do
      patch "/api/v1/events/#{event.id}/ticket_tiers/#{tier.id}",
        params: { ticket_tier: { name: "Early Bird" } },
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:ok)
      expect(tier.reload.name).to eq("Early Bird")
    end

    it "returns not found when the tier belongs to a different event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      patch "/api/v1/events/#{event.id}/ticket_tiers/#{foreign_tier.id}",
        params: { ticket_tier: { name: "Nope" } },
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:not_found)
      expect(foreign_tier.reload.name).not_to eq("Nope")
    end

    it "returns forbidden when an organizer updates a tier on someone else's event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      patch "/api/v1/events/#{other_event.id}/ticket_tiers/#{foreign_tier.id}",
        params: { ticket_tier: { name: "Hijacked" } },
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
      expect(foreign_tier.reload.name).not_to eq("Hijacked")
    end

    it "allows an admin to update a tier on another user's event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      patch "/api/v1/events/#{other_event.id}/ticket_tiers/#{foreign_tier.id}",
        params: { ticket_tier: { name: "Admin Tier" } },
        headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      expect(foreign_tier.reload.name).to eq("Admin Tier")
    end
  end

  describe "DELETE /api/v1/events/:event_id/ticket_tiers/:id" do
    it "deletes a tier when the organizer owns the event" do
      tier_to_delete = create(:ticket_tier, event: event)

      expect do
        delete "/api/v1/events/#{event.id}/ticket_tiers/#{tier_to_delete.id}",
          headers: auth_headers(organizer)
      end.to change(TicketTier, :count).by(-1)

      expect(response).to have_http_status(:no_content)
    end

    it "returns not found when the tier belongs to a different event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      expect do
        delete "/api/v1/events/#{event.id}/ticket_tiers/#{foreign_tier.id}",
          headers: auth_headers(organizer)
      end.not_to change(TicketTier, :count)

      expect(response).to have_http_status(:not_found)
    end

    it "returns forbidden when an organizer deletes a tier on someone else's event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      expect do
        delete "/api/v1/events/#{other_event.id}/ticket_tiers/#{foreign_tier.id}",
          headers: auth_headers(organizer)
      end.not_to change(TicketTier, :count)

      expect(response).to have_http_status(:forbidden)
    end

    it "allows an admin to delete a tier on another user's event" do
      foreign_tier = create(:ticket_tier, event: other_event)

      expect do
        delete "/api/v1/events/#{other_event.id}/ticket_tiers/#{foreign_tier.id}",
          headers: auth_headers(admin)
      end.to change(TicketTier, :count).by(-1)

      expect(response).to have_http_status(:no_content)
    end
  end
end
